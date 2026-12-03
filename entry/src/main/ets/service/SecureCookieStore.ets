import { asset } from '@kit.AssetStoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'SecureCookie';
const KEY_ALIAS = 'shiguangying_cookie_aes256_v1';
const ENC_FILE = 'saved_cookies.enc';
const LEGACY_FILE = 'saved_cookies.txt';
const MAGIC: number[] = [0x53, 0x47, 0x59, 0x31]; // 'SGY1'
const IV_LEN = 12;
const TAG_LEN = 16;
const AAD_BYTES = new Uint8Array([0x73, 0x67, 0x79, 0x5f, 0x63, 0x6b, 0x5f, 0x76, 0x31]);

function strToBytes(s: string): Uint8Array {
  const enc = new util.TextEncoder();
  return enc.encodeInto(s);
}

function bytesToStr(b: Uint8Array): string {
  const dec = util.TextDecoder.create('utf-8');
  return dec.decodeToString(b);
}

/**
 * Encrypts Douyin cookies on disk using AES-256-GCM whose 32-byte key lives in
 * HarmonyOS AssetStoreKit (hardware-backed keystore). Transparently migrates any
 * legacy plaintext `saved_cookies.txt` and deletes the plaintext file.
 */
export class SecureCookieStore {
  private static loadOrCreateKeyBytes(): Uint8Array | null {
    const aliasBytes = strToBytes(KEY_ALIAS);
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, aliasBytes);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const res: Array<asset.AssetMap> = asset.querySync(query);
      if (res && res.length > 0) {
        const secret = res[0].get(asset.Tag.SECRET) as Uint8Array | undefined;
        if (secret && secret.byteLength === 32) {
          return secret;
        }
      }
    } catch {
      // Asset not created yet
    }

    try {
      const rand = cryptoFramework.createRandom();
      const keyBlob = rand.generateRandomSync(32);
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, aliasBytes);
      attrs.set(asset.Tag.SECRET, keyBlob.data);
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attrs.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      asset.addSync(attrs);
      return keyBlob.data;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'AssetStoreKit key creation failed: %{public}s', String(err));
      return null;
    }
  }

  private static encrypt(plainText: string, keyBytes: Uint8Array): Uint8Array | null {
    try {
      const keyGen = cryptoFramework.createSymKeyGenerator('AES256');
      const symKey = keyGen.convertKeySync({ data: keyBytes });
      const iv = cryptoFramework.createRandom().generateRandomSync(IV_LEN).data;
      const spec: cryptoFramework.GcmParamsSpec = {
        algName: 'GcmParamsSpec',
        iv: { data: iv },
        aad: { data: AAD_BYTES },
        authTag: { data: new Uint8Array(0) },
      };
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, spec);
      const plainBytes = strToBytes(plainText);
      const ctBlob = cipher.updateSync({ data: plainBytes });
      const tagBlob = cipher.doFinalSync(null);
      if (!ctBlob || !tagBlob || tagBlob.data.byteLength !== TAG_LEN) {
        return null;
      }
      const out = new Uint8Array(4 + IV_LEN + TAG_LEN + ctBlob.data.byteLength);
      out.set(MAGIC, 0);
      out.set(iv, 4);
      out.set(tagBlob.data, 4 + IV_LEN);
      out.set(ctBlob.data, 4 + IV_LEN + TAG_LEN);
      return out;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'AES-GCM encrypt failed: %{public}s', String(err));
      return null;
    }
  }

  private static decrypt(payload: Uint8Array, keyBytes: Uint8Array): string | null {
    if (payload.byteLength <= 4 + IV_LEN + TAG_LEN) {
      return null;
    }
    for (let i = 0; i < 4; i++) {
      if (payload[i] !== MAGIC[i]) {
        return null;
      }
    }
    try {
      const iv = payload.slice(4, 4 + IV_LEN);
      const tag = payload.slice(4 + IV_LEN, 4 + IV_LEN + TAG_LEN);
      const ct = payload.slice(4 + IV_LEN + TAG_LEN);
      const keyGen = cryptoFramework.createSymKeyGenerator('AES256');
      const symKey = keyGen.convertKeySync({ data: keyBytes });
      const spec: cryptoFramework.GcmParamsSpec = {
        algName: 'GcmParamsSpec',
        iv: { data: iv },
        aad: { data: AAD_BYTES },
        authTag: { data: tag },
      };
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      cipher.initSync(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, spec);
      const p1 = cipher.updateSync({ data: ct });
      const p2 = cipher.doFinalSync(null);
      const len1 = p1 ? p1.data.byteLength : 0;
      const len2 = p2 ? p2.data.byteLength : 0;
      const merged = new Uint8Array(len1 + len2);
      if (p1 && len1 > 0) {
        merged.set(p1.data, 0);
      }
      if (p2 && len2 > 0) {
        merged.set(p2.data, len1);
      }
      return bytesToStr(merged);
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'AES-GCM decrypt failed: %{public}s', String(err));
      return null;
    }
  }

  private static removeFileIfExists(path: string): void {
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch {
      // ignore
    }
  }

  static load(filesDir: string): string {
    if (!filesDir) {
      return '';
    }
    const encPath = `${filesDir}/${ENC_FILE}`;
    const legacyPath = `${filesDir}/${LEGACY_FILE}`;

    try {
      if (fs.accessSync(encPath)) {
        const stat = fs.statSync(encPath);
        if (stat.size > 4 + IV_LEN + TAG_LEN) {
          const buf = new ArrayBuffer(stat.size);
          const f = fs.openSync(encPath, fs.OpenMode.READ_ONLY);
          let n = 0;
          try {
            n = fs.readSync(f.fd, buf);
          } finally {
            fs.closeSync(f);
          }
          if (n > 0) {
            const keyBytes = SecureCookieStore.loadOrCreateKeyBytes();
            if (keyBytes) {
              const dec = SecureCookieStore.decrypt(new Uint8Array(buf, 0, n), keyBytes);
              if (dec !== null) {
                // Ensure any leftover legacy plaintext file is wiped
                SecureCookieStore.removeFileIfExists(legacyPath);
                return dec.trim();
              }
            }
          }
        }
      }
    } catch {
      // fall through to legacy check
    }

    // One-time seamless migration from legacy plaintext saved_cookies.txt
    try {
      if (fs.accessSync(legacyPath)) {
        const plain = fs.readTextSync(legacyPath).trim();
        if (plain.length > 0) {
          const migrated = SecureCookieStore.save(filesDir, plain);
          if (migrated) {
            hilog.info(LOG_DOMAIN, LOG_TAG, 'Migrated legacy plaintext cookie to AssetStoreKit AES-256-GCM');
          }
          return plain;
        }
        SecureCookieStore.removeFileIfExists(legacyPath);
      }
    } catch {
      // ignore
    }
    return '';
  }

  static save(filesDir: string, rawCookie: string): boolean {
    if (!filesDir) {
      return false;
    }
    const encPath = `${filesDir}/${ENC_FILE}`;
    const legacyPath = `${filesDir}/${LEGACY_FILE}`;
    const trimmed = rawCookie.trim();
    if (!trimmed) {
      SecureCookieStore.removeFileIfExists(encPath);
      SecureCookieStore.removeFileIfExists(legacyPath);
      return true;
    }

    const keyBytes = SecureCookieStore.loadOrCreateKeyBytes();
    if (!keyBytes) {
      return false;
    }
    const encrypted = SecureCookieStore.encrypt(trimmed, keyBytes);
    if (!encrypted) {
      return false;
    }

    const tmpPath = `${encPath}.tmp`;
    try {
      const f = fs.openSync(tmpPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, encrypted.buffer);
      } finally {
        fs.closeSync(f);
      }
      fs.renameSync(tmpPath, encPath);
      SecureCookieStore.removeFileIfExists(legacyPath);
      return true;
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Failed to write encrypted cookie: %{public}s', String(err));
      SecureCookieStore.removeFileIfExists(tmpPath);
      return false;
    }
  }
}
