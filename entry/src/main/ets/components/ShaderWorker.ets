/**
 * Standalone @Concurrent worker entry for HarmonyOS taskpool.
 * Bakes high-resolution static RGBA_8888 ambient GPU textures once off the UI thread
 * so 120Hz scrolling across gallery cards stays completely tear-free with 0 timers!
 *
 * themeCode: 0 = sky, 1 = paper, 2 = celadon, 3 = blossom, 4 = sage, 5 = slate
 */
@Concurrent
export function computeGlintShaderBuffer(
  themeCode: number,
  isDark: boolean,
  bw: number,
  bh: number,
  aspect: number,
  simTime: number
): ArrayBuffer {
  const buf = new ArrayBuffer(bw * bh * 4);
  const data = new Uint8Array(buf);
  const invW = 1.0 / (bw - 1);
  const invH = 1.0 / (bh - 1);

  const hash1 = (ix: number, iy: number): number => {
    let h = Math.imul(ix | 0, 374761393) + Math.imul(iy | 0, 668265263);
    h = Math.imul(h ^ (h >>> 13), 1274126177);
    return ((h ^ (h >>> 16)) >>> 0) * 2.3283064365386963e-10;
  };

  const hash2x = (ix: number, iy: number): number => {
    let h = Math.imul(ix | 0, 1274126177) + Math.imul(iy | 0, 374761393);
    h = Math.imul(h ^ (h >>> 13), 668265263);
    return ((h ^ (h >>> 16)) >>> 0) * 2.3283064365386963e-10;
  };

  const hash2y = (ix: number, iy: number): number => {
    let h = Math.imul(ix | 0, 2654435761) + Math.imul(iy | 0, 2246822519);
    h = Math.imul(h ^ (h >>> 15), 3266489917);
    return ((h ^ (h >>> 16)) >>> 0) * 2.3283064365386963e-10;
  };

  const noise2 = (px: number, py: number): number => {
    const ix = Math.floor(px);
    const iy = Math.floor(py);
    const fx = px - ix;
    const fy = py - iy;
    const ux = fx * fx * (3.0 - 2.0 * fx);
    const uy = fy * fy * (3.0 - 2.0 * fy);
    const a = hash1(ix, iy);
    const b = hash1(ix + 1, iy);
    const c = hash1(ix, iy + 1);
    const d = hash1(ix + 1, iy + 1);
    const ab = a + (b - a) * ux;
    const cd = c + (d - c) * ux;
    return ab + (cd - ab) * uy;
  };

  const fbm3 = (px: number, py: number): number => {
    let v = 0.5 * noise2(px, py);
    let nx = px * 2.03 + 1.7;
    let ny = py * 2.03 + 9.2;
    v += 0.25 * noise2(nx, ny);
    nx = nx * 2.03 + 1.7;
    ny = ny * 2.03 + 9.2;
    v += 0.125 * noise2(nx, ny);
    return v;
  };

  const smoothstep = (e0: number, e1: number, x: number): number => {
    let t = (x - e0) / (e1 - e0);
    if (t < 0.0) {
      t = 0.0;
    } else if (t > 1.0) {
      t = 1.0;
    }
    return t * t * (3.0 - 2.0 * t);
  };

  const clamp01 = (x: number): number => (x < 0.0 ? 0.0 : (x > 1.0 ? 1.0 : x));

  let idx = 0;

  if (themeCode === 2) {
    // CELADON: Misty Jade Water Caustics
    const t = simTime * 0.34;
    const lum = isDark ? 0.58 : 1.0;
    const c1r = 0.08 * lum;
    const c1g = 0.41 * lum;
    const c1b = 0.36 * lum;
    const c2r = 0.24 * lum;
    const c2g = 0.64 * lum;
    const c2b = 0.56 * lum;
    const c3r = 0.68 * (isDark ? 0.52 : 1.0);
    const c3g = 0.90 * (isDark ? 0.62 : 1.0);
    const c3b = 0.85 * (isDark ? 0.60 : 1.0);
    const c4r = 0.92 * (isDark ? 0.68 : 1.0);
    const c4g = 0.99 * (isDark ? 0.82 : 1.0);
    const c4b = 0.97 * (isDark ? 0.80 : 1.0);

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      const sinPy = Math.sin(py * 3.5 + t);
      const mistMix = smoothstep(0.15, 0.95, 1.0 - uvY) * 0.40;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const qx = px * 2.85 + 0.22 * sinPy;
        const qy = py * 2.85 + 0.22 * Math.cos(px * 3.2 - t * 0.8);
        const nx = Math.floor(qx);
        const ny = Math.floor(qy);
        const fx = qx - nx;
        const fy = qy - ny;
        let md = 8.0;
        let md2 = 8.0;
        for (let j = -1; j <= 1; j++) {
          for (let i = -1; i <= 1; i++) {
            const cx = nx + i;
            const cy = ny + j;
            const ox = 0.5 + 0.42 * Math.sin(t + 6.2831 * hash2x(cx, cy));
            const oy = 0.5 + 0.42 * Math.sin(t + 6.2831 * hash2y(cx, cy));
            const rx = i + ox - fx;
            const ry = j + oy - fy;
            const d = rx * rx + ry * ry;
            if (d < md) {
              md2 = md;
              md = d;
            } else if (d < md2) {
              md2 = d;
            }
          }
        }
        const d1 = Math.sqrt(md);
        const dEdge = Math.sqrt(md2) - d1;
        const web = smoothstep(0.24, 0.0, dEdge);
        const invD1 = clamp01(1.0 - d1);
        const caustic = clamp01(web * 0.82 + invD1 * invD1 * invD1 * 0.28);

        const baseMix = clamp01(uvY * 0.85 + 0.15 * Math.sin(uvX * 3.0));
        let r = c1r + (c2r - c1r) * baseMix;
        let g = c1g + (c2g - c1g) * baseMix;
        let b = c1b + (c2b - c1b) * baseMix;
        r = r + (c3r - r) * mistMix;
        g = g + (c3g - g) * mistMix;
        b = b + (c3b - b) * mistMix;
        const cm = caustic * 0.52;
        r = r + (c4r - r) * cm;
        g = g + (c4g - g) * cm;
        b = b + (c4b - b) * cm;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  } else if (themeCode === 1) {
    // PAPER SILK: Watercolor Parchment × Warm Gold Silk
    const t = simTime * 0.22;
    const pIvR = isDark ? 0.165 : 0.972;
    const pIvG = isDark ? 0.130 : 0.950;
    const pIvB = isDark ? 0.098 : 0.912;
    const wSnR = isDark ? 0.115 : 0.892;
    const wSnG = isDark ? 0.088 : 0.834;
    const wSnB = isDark ? 0.068 : 0.752;
    const aprR = isDark ? 0.285 : 0.940;
    const aprG = isDark ? 0.195 : 0.822;
    const aprB = isDark ? 0.125 : 0.706;
    const celR = isDark ? 0.145 : 0.804;
    const celG = isDark ? 0.185 : 0.872;
    const celB = isDark ? 0.178 : 0.864;
    const sunR = isDark ? 0.440 : 1.000;
    const sunG = isDark ? 0.330 : 0.986;
    const sunB = isDark ? 0.215 : 0.948;
    const gldR = isDark ? 0.620 : 0.755;
    const gldG = isDark ? 0.460 : 0.625;
    const gldB = isDark ? 0.295 : 0.475;

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const qx = px * 1.48;
        const qy = py * 1.48;
        const w1 = fbm3(qx + t * 0.22, qy - t * 0.14);
        const w2 = fbm3(qx * 1.65 + w1 * 2.25 - t * 0.15, qy * 1.65 - w1 * 1.85 + t * 0.11);
        const fold = Math.sin((px * 3.6 - py * 2.3) + w2 * 5.6 - t * 0.85) * 0.5 + 0.5;
        const fc = smoothstep(0.42, 0.98, fold);
        const crest = fc * fc;
        const d1 = (w2 - 0.54) * 14.0;
        const d2 = (w2 - 0.34) * 16.0;
        const inkEdge = clamp01(Math.exp(-(d1 * d1)) * 0.62 + Math.exp(-(d2 * d2)) * 0.45);
        const sunWash = smoothstep(-0.15, 1.05, (uvX * 0.55 + uvY * 0.75) + (w1 - 0.5) * 0.32);

        const m0 = smoothstep(0.18, 0.78, w1 * 0.52 + fold * 0.48);
        let r = wSnR + (pIvR - wSnR) * m0;
        let g = wSnG + (pIvG - wSnG) * m0;
        let b = wSnB + (pIvB - wSnB) * m0;
        const m1 = smoothstep(0.42, 0.86, w2) * 0.46;
        r = r + (aprR - r) * m1;
        g = g + (aprG - g) * m1;
        b = b + (aprB - b) * m1;
        const m2 = smoothstep(0.48, 0.88, 1.0 - w1) * 0.36;
        r = r + (celR - r) * m2;
        g = g + (celG - g) * m2;
        b = b + (celB - b) * m2;
        const m3 = clamp01(crest * 0.54 + sunWash * 0.18);
        r = r + (sunR - r) * m3;
        g = g + (sunG - g) * m3;
        b = b + (sunB - b) * m3;
        const m4 = inkEdge * 0.42;
        r = r + (gldR - r) * m4;
        g = g + (gldG - g) * m4;
        b = b + (gldB - b) * m4;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  } else if (themeCode === 4) {
    // SAGE (KOMOREBI RINGS): Dappled Canopy × Topographic Contours
    const t = simTime * 0.18;
    const cosA = Math.cos(0.56);
    const sinA = Math.sin(0.56);
    const ivR = isDark ? 0.135 : 0.962;
    const ivG = isDark ? 0.180 : 0.938;
    const ivB = isDark ? 0.148 : 0.895;
    const wlR = isDark ? 0.088 : 0.906;
    const wlG = isDark ? 0.122 : 0.860;
    const wlB = isDark ? 0.098 : 0.792;
    const lfR = isDark ? 0.055 : 0.792;
    const lfG = isDark ? 0.082 : 0.738;
    const lfB = isDark ? 0.065 : 0.662;
    const sgR = isDark ? 0.175 : 0.840;
    const sgG = isDark ? 0.245 : 0.864;
    const sgB = isDark ? 0.195 : 0.834;
    const snR = isDark ? 0.275 : 1.000;
    const snG = isDark ? 0.365 : 0.978;
    const snB = isDark ? 0.295 : 0.916;
    const umR = isDark ? 0.420 : 0.615;
    const umG = isDark ? 0.535 : 0.530;
    const umB = isDark ? 0.445 : 0.428;

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const dx = t * 0.14;
        const dy = -t * 0.09;
        const e1 = fbm3(px * 1.35 + dx, py * 1.35 + dy);
        const e2 = fbm3(px * 2.45 + e1 * 1.5 - dx * 0.7, py * 2.45 - e1 * 1.2 - dy * 0.7);
        const elev = e1 * 0.62 + e2 * 0.38;
        const phase = elev * 7.6 + Math.sin(t * 0.45 + px * 0.9) * 0.16;
        const pFrac = phase - Math.floor(phase);
        const pHalfFrac = phase * 0.5 - Math.floor(phase * 0.5);
        const cLine = smoothstep(0.085, 0.014, Math.abs(pFrac - 0.5));
        const mLine = smoothstep(0.060, 0.010, Math.abs(pHalfFrac - 0.5));

        const spx = cosA * px - sinA * py;
        const spy = sinA * px + cosA * py;
        const sway = Math.sin(t * 0.95 + spy * 1.8) * 0.14 + Math.cos(t * 0.65 - spx * 1.4) * 0.09;
        const canA = fbm3(spx * 2.1 + sway, spy * 1.35 - t * 0.12);
        const canB = fbm3(spx * 3.6 - sway * 1.2 + canA * 0.8, spy * 2.4 + t * 0.09 + canA * 0.8);
        const leafShadow = smoothstep(0.42, 0.72, canA * 0.55 + canB * 0.45);
        const sunCorr = smoothstep(-0.18, 0.95, (uvX * 0.65 + uvY * 0.85) - 0.14 + (e1 - 0.5) * 0.26);
        const sunbeam = clamp01((1.0 - leafShadow * 0.76) * sunCorr);

        const baseMix = smoothstep(0.24, 0.78, elev);
        let r = wlR + (ivR - wlR) * baseMix;
        let g = wlG + (ivG - wlG) * baseMix;
        let b = wlB + (ivB - wlB) * baseMix;
        const sageMix = smoothstep(0.55, 0.88, e2) * 0.28;
        r = r + (sgR - r) * sageMix;
        g = g + (sgG - g) * sageMix;
        b = b + (sgB - b) * sageMix;
        const lfMix = leafShadow * 0.38;
        r = r + (lfR - r) * lfMix;
        g = g + (lfG - g) * lfMix;
        b = b + (lfB - b) * lfMix;
        const sbMix = sunbeam * 0.48;
        r = r + (snR - r) * sbMix;
        g = g + (snG - g) * sbMix;
        b = b + (snB - b) * sbMix;
        const lineMix = (cLine * 0.28 + mLine * 0.22) * 0.95;
        r = r + (umR - r) * lineMix;
        g = g + (umG - g) * lineMix;
        b = b + (umB - b) * lineMix;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  } else if (themeCode === 3) {
    // BLOSSOM (LAMA): Velvet Crimson Liquid
    const t = simTime * 0.24;
    const lum = isDark ? 0.64 : 1.0;
    const rDark = 0.39 * lum;
    const gDark = 0.055 * lum;
    const bDark = 0.072 * lum;
    const rDeep = 0.73 * lum;
    const gDeep = 0.135 * lum;
    const bDeep = 0.145 * lum;
    const rScar = 0.89 * lum;
    const gScar = 0.24 * lum;
    const bScar = 0.22 * lum;

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const qx = px * 2.15;
        const qy = py * 2.15;
        const w1 = fbm3(qx + t * 0.26, qy - t * 0.18);
        const w2 = fbm3(qx * 1.8 + w1 * 2.1 + t * 0.16, qy * 1.8 - w1 * 1.5 + t * 0.16);
        const ripple = Math.sin((px * 9.5 + py * 4.5) + w2 * 6.8 - t * 1.05) * 0.5 + 0.5;
        const fluid = clamp01(w2 * 0.72 + ripple * 0.28);

        const s1 = smoothstep(0.15, 0.62, fluid);
        let r = rDark + (rDeep - rDark) * s1;
        let g = gDark + (gDeep - gDark) * s1;
        let b = bDark + (bDeep - bDark) * s1;
        const s2 = smoothstep(0.55, 0.95, fluid);
        r = r + (rScar - r) * s2;
        g = g + (gScar - g) * s2;
        b = b + (bScar - b) * s2;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  } else if (themeCode === 5) {
    // SLATE: Nordic Moonlight Silver-Indigo Silk
    const t = simTime * 0.24;
    const dR = isDark ? 0.068 : 0.155;
    const dG = isDark ? 0.095 : 0.220;
    const dB = isDark ? 0.165 : 0.345;
    const nR = isDark ? 0.140 : 0.320;
    const nG = isDark ? 0.200 : 0.435;
    const nB = isDark ? 0.335 : 0.625;
    const lR = isDark ? 0.295 : 0.620;
    const lG = isDark ? 0.305 : 0.640;
    const lB = isDark ? 0.515 : 0.865;
    const sR = isDark ? 0.620 : 0.895;
    const sG = isDark ? 0.715 : 0.935;
    const sB = isDark ? 0.895 : 0.992;

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const qx = px * 1.75;
        const qy = py * 1.75;
        const w1 = fbm3(qx + t * 0.20, qy - t * 0.15);
        const w2 = fbm3(qx * 1.78 + w1 * 2.0 - t * 0.14, qy * 1.78 - w1 * 1.6 + t * 0.12);
        const fold = Math.sin((px * 4.4 + py * 2.8) + w2 * 5.6 - t * 0.92) * 0.5 + 0.5;
        const fc = smoothstep(0.48, 0.98, fold);
        const ridge = fc * fc;

        const m0 = smoothstep(0.15, 0.76, w1 * 0.60 + fold * 0.40);
        let r = dR + (nR - dR) * m0;
        let g = dG + (nG - dG) * m0;
        let b = dB + (nB - dB) * m0;
        const m1 = smoothstep(0.45, 0.90, w2) * 0.48;
        r = r + (lR - r) * m1;
        g = g + (lG - g) * m1;
        b = b + (lB - b) * m1;
        const m2 = ridge * 0.44;
        r = r + (sR - r) * m2;
        g = g + (sG - g) * m2;
        b = b + (sB - b) * m2;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  } else {
    // SKY: Soft Mist-Blue Daylight / Sapphire Night
    const t = simTime * 0.22;
    const aR = isDark ? 0.055 : 0.945;
    const aG = isDark ? 0.088 : 0.968;
    const aB = isDark ? 0.165 : 0.996;
    const bR = isDark ? 0.095 : 0.840;
    const bG = isDark ? 0.165 : 0.908;
    const bB = isDark ? 0.305 : 0.988;
    const zR = isDark ? 0.165 : 0.580;
    const zG = isDark ? 0.345 : 0.775;
    const zB = isDark ? 0.640 : 0.988;

    for (let y = 0; y < bh; y++) {
      const uvY = 1.0 - y * invH;
      const py = uvY;
      for (let x = 0; x < bw; x++) {
        const uvX = x * invW;
        const px = uvX * aspect;
        const qx = px * 1.42;
        const qy = py * 1.42;
        const w1 = fbm3(qx + t * 0.22, qy - t * 0.14);
        const w2 = fbm3(qx * 1.65 + w1 * 1.85 - t * 0.14, qy * 1.65 - w1 * 1.40 + t * 0.11);
        const m0 = smoothstep(0.15, 0.85, w1 * 0.58 + uvX * 0.42);
        let r = aR + (bR - aR) * m0;
        let g = aG + (bG - aG) * m0;
        let b = aB + (bB - aB) * m0;
        const m1 = smoothstep(0.38, 0.88, w2) * 0.40;
        r = r + (zR - r) * m1;
        g = g + (zG - g) * m1;
        b = b + (zB - b) * m1;

        data[idx] = Math.min(255, Math.max(0, (r * 255) | 0));
        data[idx + 1] = Math.min(255, Math.max(0, (g * 255) | 0));
        data[idx + 2] = Math.min(255, Math.max(0, (b * 255) | 0));
        data[idx + 3] = 255;
        idx += 4;
      }
    }
  }

  return buf;
}
