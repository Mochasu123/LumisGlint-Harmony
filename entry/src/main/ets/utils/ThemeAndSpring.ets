import { curves, uiMaterial } from '@kit.ArkUI';
import { GalleryAmbientTheme, MotionSpringStyle, ToastKind } from '../model/DouyinModels';

/**
 * Shared visual tokens for LumisGlint:
 * - 6 curated Living-Shader Light & Dark palettes (晴空纯净 / 流光宣纸 / 雾光玉青 / 丝绒绯红 / 树影年轮 / 月光石板)
 * - Dual Classic Solid vs Translucent Crystal Glass card architecture (120Hz zero backdropBlur)
 * - Native API 26 HarmonyOS Immersive Liquid Glass material presets
 * - 120Hz Bouncy (underdamped) & Linear Spring (critically-damped) physics curves
 * - iOS-inspired adaptive color math for Gallery Tags
 */

export interface GalleryAmbientPalette {
  id: GalleryAmbientTheme;
  title: string;
  subtitle: string;
  bgTop: string;
  bgBase: string;
  bgBottom: string;
  glowA: string;
  glowAMid: string;
  glowB: string;
  glowBMid: string;
  glowC: string;
  dotA: string;
  dotB: string;
  dotC: string;
  cardBg: string;
  inputBg: string;
  pillBg: string;
  border: string;
  divider: string;
  shadow: string;
  textPrimary: string;
  textSecondary: string;
  textTertiary: string;
  dockMask: string;
  glassTint: string;
  sheetTint: string;
}

export interface VisualSurfacePalette {
  bgPage: string;
  bgCardSolid: string;
  bgCardGlass: string;
  solidBorder: string;
  glassBorder: string;
  inputBg: string;
  inputBgGlass: string;
  pillBg: string;
  pillBgGlass: string;
  divider: string;
  shadow: string;
  textPrimary: string;
  textSecondary: string;
  textTertiary: string;
  accent: string;
  accentSoft: string;
  dockMask: string;
  ambientOpacity: number;
  ambientOpacityGlass: number;
  headerIsDark: boolean;
  headerGradStart: string;
  headerGradEnd: string;
  headerScrimStart: string;
  headerScrimEnd: string;
  headerInk: string;
  headerInkSub: string;
  headerPillBg: string;
  headerPillBorder: string;
}

export const GALLERY_AMBIENT_THEMES: GalleryAmbientPalette[] = [
  {
    id: 'sky',
    title: '晴空纯净',
    subtitle: '雾蓝微光 · 液态玻璃',
    bgTop: '#F8FBFF',
    bgBase: '#F1F4F8',
    bgBottom: '#E9EFF7',
    glowA: 'rgba(147, 197, 253, 0.24)',
    glowAMid: 'rgba(147, 197, 253, 0.08)',
    glowB: 'rgba(191, 219, 254, 0.24)',
    glowBMid: 'rgba(191, 219, 254, 0.08)',
    glowC: 'rgba(224, 231, 255, 0.16)',
    dotA: '#0A59F7',
    dotB: '#60A5FA',
    dotC: '#DBEAFE',
    cardBg: '#FFFFFF',
    inputBg: '#EFF3F8',
    pillBg: '#E8EEF6',
    border: 'rgba(15, 23, 42, 0.08)',
    divider: 'rgba(15, 23, 42, 0.07)',
    shadow: 'rgba(15, 23, 42, 0.05)',
    textPrimary: '#111827',
    textSecondary: '#4B5563',
    textTertiary: '#9CA3AF',
    dockMask: '#CCF1F4F8',
    glassTint: 'rgba(244, 249, 255, 0.36)',
    sheetTint: 'rgba(246, 250, 255, 0.68)',
  },
  {
    id: 'paper',
    title: '流光宣纸',
    subtitle: '暖金绸光 × 水彩宣纸',
    bgTop: '#FAF6EE',
    bgBase: '#F7F2E9',
    bgBottom: '#F1E8DA',
    glowA: 'rgba(240, 209, 180, 0.54)',
    glowAMid: 'rgba(240, 209, 180, 0.22)',
    glowB: 'rgba(205, 222, 220, 0.58)',
    glowBMid: 'rgba(205, 222, 220, 0.22)',
    glowC: 'rgba(228, 213, 192, 0.34)',
    dotA: '#F7F0E4',
    dotB: '#E8CEB0',
    dotC: '#B8875A',
    cardBg: '#FFFDF9',
    inputBg: 'rgba(235, 224, 206, 0.52)',
    pillBg: 'rgba(232, 221, 203, 0.66)',
    border: 'rgba(158, 134, 107, 0.22)',
    divider: 'rgba(158, 134, 107, 0.16)',
    shadow: 'rgba(120, 96, 68, 0.09)',
    textPrimary: '#241D17',
    textSecondary: '#6B5D50',
    textTertiary: '#9B8D7F',
    dockMask: '#CCF7F2E9',
    glassTint: 'rgba(255, 250, 240, 0.38)',
    sheetTint: 'rgba(250, 245, 236, 0.66)',
  },
  {
    id: 'celadon',
    title: '雾光玉青',
    subtitle: '翡翠水波 × 焦散光网',
    bgTop: '#F1F8F6',
    bgBase: '#ECF5F2',
    bgBottom: '#E2EFEA',
    glowA: 'rgba(148, 222, 210, 0.52)',
    glowAMid: 'rgba(148, 222, 210, 0.20)',
    glowB: 'rgba(186, 226, 244, 0.48)',
    glowBMid: 'rgba(186, 226, 244, 0.18)',
    glowC: 'rgba(206, 238, 230, 0.34)',
    dotA: '#14695C',
    dotB: '#379F8A',
    dotC: '#9CE0D2',
    cardBg: '#FFFFFF',
    inputBg: 'rgba(210, 232, 226, 0.52)',
    pillBg: 'rgba(206, 229, 223, 0.64)',
    border: 'rgba(22, 123, 104, 0.18)',
    divider: 'rgba(22, 123, 104, 0.13)',
    shadow: 'rgba(18, 89, 76, 0.08)',
    textPrimary: '#122421',
    textSecondary: '#4D6B65',
    textTertiary: '#829D97',
    dockMask: '#CCECF5F2',
    glassTint: 'rgba(240, 250, 247, 0.38)',
    sheetTint: 'rgba(238, 248, 245, 0.66)',
  },
  {
    id: 'blossom',
    title: '丝绒绯红',
    subtitle: '绯红流体 × 柔光泡沫',
    bgTop: '#FCF5F5',
    bgBase: '#FAF4F3',
    bgBottom: '#F4EAE8',
    glowA: 'rgba(242, 148, 140, 0.44)',
    glowAMid: 'rgba(242, 148, 140, 0.18)',
    glowB: 'rgba(240, 206, 198, 0.46)',
    glowBMid: 'rgba(240, 206, 198, 0.18)',
    glowC: 'rgba(235, 198, 204, 0.30)',
    dotA: '#630E12',
    dotB: '#C52C2E',
    dotC: '#F2948C',
    cardBg: '#FFFFFF',
    inputBg: 'rgba(240, 224, 222, 0.56)',
    pillBg: 'rgba(242, 226, 224, 0.68)',
    border: 'rgba(190, 38, 41, 0.16)',
    divider: 'rgba(170, 92, 96, 0.14)',
    shadow: 'rgba(122, 18, 23, 0.08)',
    textPrimary: '#241416',
    textSecondary: '#6E5558',
    textTertiary: '#9E8589',
    dockMask: '#CCFAF4F3',
    glassTint: 'rgba(255, 247, 246, 0.38)',
    sheetTint: 'rgba(252, 244, 243, 0.66)',
  },
  {
    id: 'sage',
    title: '树影年轮',
    subtitle: '午后斑驳 × 山海等高线',
    bgTop: '#F5F4EE',
    bgBase: '#F4F2EC',
    bgBottom: '#EAE7DC',
    glowA: 'rgba(202, 226, 196, 0.54)',
    glowAMid: 'rgba(202, 226, 196, 0.22)',
    glowB: 'rgba(234, 222, 190, 0.54)',
    glowBMid: 'rgba(234, 222, 190, 0.22)',
    glowC: 'rgba(212, 228, 214, 0.36)',
    dotA: '#F4EEE2',
    dotB: '#C7D3C2',
    dotC: '#5E7C64',
    cardBg: '#FFFEFA',
    inputBg: 'rgba(222, 226, 214, 0.54)',
    pillBg: 'rgba(220, 226, 214, 0.66)',
    border: 'rgba(78, 110, 86, 0.20)',
    divider: 'rgba(78, 110, 86, 0.14)',
    shadow: 'rgba(56, 82, 63, 0.08)',
    textPrimary: '#20221D',
    textSecondary: '#5D6458',
    textTertiary: '#8D9587',
    dockMask: '#CCF4F2EC',
    glassTint: 'rgba(248, 250, 244, 0.38)',
    sheetTint: 'rgba(245, 246, 240, 0.66)',
  },
  {
    id: 'slate',
    title: '月光石板',
    subtitle: '北欧银蓝 × 霜月流光',
    bgTop: '#F2F5FB',
    bgBase: '#EEF2F8',
    bgBottom: '#E4EAF4',
    glowA: 'rgba(176, 206, 248, 0.52)',
    glowAMid: 'rgba(176, 206, 248, 0.20)',
    glowB: 'rgba(208, 198, 245, 0.48)',
    glowBMid: 'rgba(208, 198, 245, 0.18)',
    glowC: 'rgba(208, 224, 244, 0.34)',
    dotA: '#273859',
    dotB: '#5473A4',
    dotC: '#B9C8F2',
    cardBg: '#FFFFFF',
    inputBg: 'rgba(215, 224, 238, 0.52)',
    pillBg: 'rgba(212, 222, 238, 0.64)',
    border: 'rgba(65, 92, 140, 0.18)',
    divider: 'rgba(65, 92, 140, 0.14)',
    shadow: 'rgba(39, 56, 89, 0.08)',
    textPrimary: '#192231',
    textSecondary: '#48556B',
    textTertiary: '#78869C',
    dockMask: '#CCEEF2F8',
    glassTint: 'rgba(243, 247, 253, 0.38)',
    sheetTint: 'rgba(239, 244, 252, 0.66)',
  },
];

const SKY_LIGHT: VisualSurfacePalette = {
  bgPage: '#F1F4F8',
  bgCardSolid: '#FFFFFF',
  bgCardGlass: '#78FFFFFF',
  solidBorder: 'rgba(15, 23, 42, 0.07)',
  glassBorder: '#A8CBDDF8',
  inputBg: '#EEF2F7',
  inputBgGlass: '#78F0F5FC',
  pillBg: '#E8EEF6',
  pillBgGlass: '#85EBF2FB',
  divider: '#EAEFF5',
  shadow: 'rgba(15, 23, 42, 0.05)',
  textPrimary: '#111827',
  textSecondary: '#4B5563',
  textTertiary: '#8B95A5',
  accent: '#0A59F7',
  accentSoft: '#EAF1FF',
  dockMask: '#CCF1F4F8',
  ambientOpacity: 0.14,
  ambientOpacityGlass: 0.48,
  headerIsDark: false,
  headerGradStart: '#EEF5FF',
  headerGradEnd: '#DFECFF',
  headerScrimStart: '#28FFFFFF',
  headerScrimEnd: '#08FFFFFF',
  headerInk: '#111827',
  headerInkSub: '#475569',
  headerPillBg: '#7AFFFFFF',
  headerPillBorder: '#99B8D0F5',
};

const SKY_DARK: VisualSurfacePalette = {
  bgPage: '#060A12',
  bgCardSolid: '#141B27',
  bgCardGlass: '#66152238',
  solidBorder: 'rgba(255, 255, 255, 0.07)',
  glassBorder: '#4D7DB4FF',
  inputBg: '#1D2636',
  inputBgGlass: '#701E2B42',
  pillBg: '#202B3D',
  pillBgGlass: '#7A22314A',
  divider: '#222D40',
  shadow: 'rgba(0, 0, 0, 0.38)',
  textPrimary: '#F3F6FC',
  textSecondary: '#9CA8BE',
  textTertiary: '#6D7A92',
  accent: '#4A8CFF',
  accentSoft: '#162848',
  dockMask: '#CC060A12',
  ambientOpacity: 0.16,
  ambientOpacityGlass: 0.50,
  headerIsDark: true,
  headerGradStart: '#0B162C',
  headerGradEnd: '#142B52',
  headerScrimStart: '#52060B18',
  headerScrimEnd: '#1E060B18',
  headerInk: '#F6F9FF',
  headerInkSub: '#B7CEF5',
  headerPillBg: '#2CE8F1FF',
  headerPillBorder: '#4090B8FF',
};

const PAPER_LIGHT: VisualSurfacePalette = {
  bgPage: '#F7F2E9',
  bgCardSolid: '#FFFDF9',
  bgCardGlass: '#62FFFDF8',
  solidBorder: 'rgba(158, 134, 107, 0.22)',
  glassBorder: '#A3C9B295',
  inputBg: 'rgba(235, 224, 206, 0.52)',
  inputBgGlass: '#78F5EDE0',
  pillBg: 'rgba(232, 221, 203, 0.66)',
  pillBgGlass: '#85F2E7D8',
  divider: '#E7DDD0',
  shadow: 'rgba(120, 96, 68, 0.09)',
  textPrimary: '#241D17',
  textSecondary: '#6B5D50',
  textTertiary: '#9B8D7F',
  accent: '#9E6234',
  accentSoft: '#F6EAE0',
  dockMask: '#CCF7F2E9',
  ambientOpacity: 0.24,
  ambientOpacityGlass: 0.85,
  headerIsDark: false,
  headerGradStart: '#F5EDE0',
  headerGradEnd: '#E7D4BC',
  headerScrimStart: '#26FFFBF3',
  headerScrimEnd: '#08FFFBF3',
  headerInk: '#1A130D',
  headerInkSub: '#473628',
  headerPillBg: '#66FFFDF8',
  headerPillBorder: '#8CBFA587',
};

const PAPER_DARK: VisualSurfacePalette = {
  bgPage: '#14110E',
  bgCardSolid: '#201B16',
  bgCardGlass: '#66241E18',
  solidBorder: '#3A3026',
  glassBorder: '#4DE3C6A4',
  inputBg: '#2C251E',
  inputBgGlass: '#70312820',
  pillBg: '#2F271F',
  pillBgGlass: '#7A382E24',
  divider: '#3A3026',
  shadow: 'rgba(0, 0, 0, 0.36)',
  textPrimary: '#F5EFE7',
  textSecondary: '#B7A797',
  textTertiary: '#807163',
  accent: '#D99962',
  accentSoft: '#382515',
  dockMask: '#CC14110E',
  ambientOpacity: 0.18,
  ambientOpacityGlass: 0.56,
  headerIsDark: true,
  headerGradStart: '#2A2018',
  headerGradEnd: '#4A3828',
  headerScrimStart: '#4C140F0A',
  headerScrimEnd: '#1C140F0A',
  headerInk: '#FBF5EC',
  headerInkSub: '#DFCBB4',
  headerPillBg: '#2AFFF3E2',
  headerPillBorder: '#3CDFC19E',
};

const CELADON_LIGHT: VisualSurfacePalette = {
  bgPage: '#F2F8F6',
  bgCardSolid: '#FFFFFF',
  bgCardGlass: '#6BFFFFFF',
  solidBorder: 'rgba(22, 123, 104, 0.16)',
  glassBorder: '#9EB4DCD2',
  inputBg: '#E6F2EE',
  inputBgGlass: '#78E8F6F2',
  pillBg: '#E2F0EC',
  pillBgGlass: '#85E2F4EE',
  divider: '#DCEAE6',
  shadow: 'rgba(18, 89, 76, 0.08)',
  textPrimary: '#122421',
  textSecondary: '#4D6B65',
  textTertiary: '#829D97',
  accent: '#167B68',
  accentSoft: '#E2F5F0',
  dockMask: '#CCF2F8F6',
  ambientOpacity: 0.11,
  ambientOpacityGlass: 0.34,
  headerIsDark: true,
  headerGradStart: '#14695C',
  headerGradEnd: '#379F8A',
  headerScrimStart: '#54072620',
  headerScrimEnd: '#20072620',
  headerInk: '#FFFFFF',
  headerInkSub: '#D6FAF2',
  headerPillBg: '#3A0B322B',
  headerPillBorder: '#50E2FFF8',
};

const CELADON_DARK: VisualSurfacePalette = {
  bgPage: '#081312',
  bgCardSolid: '#10201E',
  bgCardGlass: '#66122422',
  solidBorder: '#223E3A',
  glassBorder: '#4DA6F2E2',
  inputBg: '#182E2B',
  inputBgGlass: '#701A3330',
  pillBg: '#19312E',
  pillBgGlass: '#7A1E3B37',
  divider: '#223E3A',
  shadow: 'rgba(0, 0, 0, 0.38)',
  textPrimary: '#ECF7F5',
  textSecondary: '#93B4AD',
  textTertiary: '#60827B',
  accent: '#3BC4AA',
  accentSoft: '#103831',
  dockMask: '#CC081312',
  ambientOpacity: 0.15,
  ambientOpacityGlass: 0.45,
  headerIsDark: true,
  headerGradStart: '#0C3E36',
  headerGradEnd: '#1E6B5E',
  headerScrimStart: '#54061B18',
  headerScrimEnd: '#20061B18',
  headerInk: '#F2FFFC',
  headerInkSub: '#BCECE2',
  headerPillBg: '#28E6FFF9',
  headerPillBorder: '#3AB5F2E4',
};

const BLOSSOM_LIGHT: VisualSurfacePalette = {
  bgPage: '#FAF4F3',
  bgCardSolid: '#FFFFFF',
  bgCardGlass: '#6BFFFFFF',
  solidBorder: 'rgba(190, 38, 41, 0.15)',
  glassBorder: '#9EE8C6C2',
  inputBg: '#F4EAE8',
  inputBgGlass: '#78F8ECEA',
  pillBg: '#F2E6E4',
  pillBgGlass: '#85F6E8E6',
  divider: '#EDE0DE',
  shadow: 'rgba(122, 18, 23, 0.08)',
  textPrimary: '#241416',
  textSecondary: '#6E5558',
  textTertiary: '#9E8589',
  accent: '#BE2629',
  accentSoft: '#FBEAE8',
  dockMask: '#CCFAF4F3',
  ambientOpacity: 0.09,
  ambientOpacityGlass: 0.28,
  headerIsDark: true,
  headerGradStart: '#630E12',
  headerGradEnd: '#BA2225',
  headerScrimStart: '#44260407',
  headerScrimEnd: '#14260407',
  headerInk: '#FFF9F7',
  headerInkSub: '#F8D4CE',
  headerPillBg: '#30FFF2EE',
  headerPillBorder: '#44FFF2EE',
};

const BLOSSOM_DARK: VisualSurfacePalette = {
  bgPage: '#14090B',
  bgCardSolid: '#1F1013',
  bgCardGlass: '#66221115',
  solidBorder: '#381E23',
  glassBorder: '#4DFFCBC5',
  inputBg: '#2C171B',
  inputBgGlass: '#70341A20',
  pillBg: '#2E181C',
  pillBgGlass: '#7A381D23',
  divider: '#381E23',
  shadow: 'rgba(0, 0, 0, 0.40)',
  textPrimary: '#F6EDED',
  textSecondary: '#BFA4A8',
  textTertiary: '#866C70',
  accent: '#EB5757',
  accentSoft: '#3D151A',
  dockMask: '#CC14090B',
  ambientOpacity: 0.15,
  ambientOpacityGlass: 0.44,
  headerIsDark: true,
  headerGradStart: '#43090C',
  headerGradEnd: '#82151B',
  headerScrimStart: '#54140204',
  headerScrimEnd: '#24140204',
  headerInk: '#FFF6F4',
  headerInkSub: '#F0C4BE',
  headerPillBg: '#2AFFF0EC',
  headerPillBorder: '#3AFFD8D2',
};

const SAGE_LIGHT: VisualSurfacePalette = {
  bgPage: '#F4F2EC',
  bgCardSolid: '#FFFEFA',
  bgCardGlass: '#62FFFEFA',
  solidBorder: 'rgba(78, 110, 86, 0.20)',
  glassBorder: '#9EB2BCA6',
  inputBg: '#ECEAE0',
  inputBgGlass: '#78F0EFE6',
  pillBg: '#E9E6DC',
  pillBgGlass: '#85EDEBE0',
  divider: '#E1DDD2',
  shadow: 'rgba(56, 82, 63, 0.08)',
  textPrimary: '#20221D',
  textSecondary: '#5D6458',
  textTertiary: '#8D9587',
  accent: '#4E6E56',
  accentSoft: '#E6F0E8',
  dockMask: '#CCF4F2EC',
  ambientOpacity: 0.22,
  ambientOpacityGlass: 0.82,
  headerIsDark: false,
  headerGradStart: '#F2ECE0',
  headerGradEnd: '#DFD8C8',
  headerScrimStart: '#26FAF7F0',
  headerScrimEnd: '#08FAF7F0',
  headerInk: '#161B14',
  headerInkSub: '#3D4739',
  headerPillBg: '#66FFFEFA',
  headerPillBorder: '#8CA6B09E',
};

const SAGE_DARK: VisualSurfacePalette = {
  bgPage: '#0D120E',
  bgCardSolid: '#161E18',
  bgCardGlass: '#661A251D',
  solidBorder: '#28362B',
  glassBorder: '#4DB6D6BE',
  inputBg: '#1F2A22',
  inputBgGlass: '#70243228',
  pillBg: '#212E24',
  pillBgGlass: '#7A27382B',
  divider: '#28362B',
  shadow: 'rgba(0, 0, 0, 0.38)',
  textPrimary: '#EEF3EE',
  textSecondary: '#9FB0A2',
  textTertiary: '#6D7F70',
  accent: '#74A881',
  accentSoft: '#19311F',
  dockMask: '#CC0D120E',
  ambientOpacity: 0.16,
  ambientOpacityGlass: 0.54,
  headerIsDark: true,
  headerGradStart: '#162419',
  headerGradEnd: '#273F2D',
  headerScrimStart: '#4C0A120C',
  headerScrimEnd: '#1C0A120C',
  headerInk: '#F1F6F0',
  headerInkSub: '#C6D9C9',
  headerPillBg: '#28ECFAEE',
  headerPillBorder: '#3AB2CFB8',
};

const SLATE_LIGHT: VisualSurfacePalette = {
  bgPage: '#EEF2F8',
  bgCardSolid: '#FFFFFF',
  bgCardGlass: '#6BFCFDFF',
  solidBorder: 'rgba(65, 92, 140, 0.16)',
  glassBorder: '#9EB8C9E8',
  inputBg: '#E4EAF4',
  inputBgGlass: '#78E8EFFA',
  pillBg: '#DFE7F3',
  pillBgGlass: '#85E2EBF8',
  divider: '#DAE2EF',
  shadow: 'rgba(39, 56, 89, 0.08)',
  textPrimary: '#192231',
  textSecondary: '#48556B',
  textTertiary: '#78869C',
  accent: '#3B5998',
  accentSoft: '#E5ECFA',
  dockMask: '#CCEEF2F8',
  ambientOpacity: 0.11,
  ambientOpacityGlass: 0.34,
  headerIsDark: true,
  headerGradStart: '#273859',
  headerGradEnd: '#5473A4',
  headerScrimStart: '#4E121B2E',
  headerScrimEnd: '#1C121B2E',
  headerInk: '#FFFFFF',
  headerInkSub: '#D7E3F8',
  headerPillBg: '#32EEF4FF',
  headerPillBorder: '#4AC8DCFF',
};

const SLATE_DARK: VisualSurfacePalette = {
  bgPage: '#090E18',
  bgCardSolid: '#131B2B',
  bgCardGlass: '#66182338',
  solidBorder: '#24314A',
  glassBorder: '#4DA6C2F5',
  inputBg: '#1B253A',
  inputBgGlass: '#70202D47',
  pillBg: '#1D2940',
  pillBgGlass: '#7A23324F',
  divider: '#24314A',
  shadow: 'rgba(0, 0, 0, 0.40)',
  textPrimary: '#F0F4FC',
  textSecondary: '#9AA8C2',
  textTertiary: '#6A7894',
  accent: '#7FA8F8',
  accentSoft: '#192948',
  dockMask: '#CC090E18',
  ambientOpacity: 0.16,
  ambientOpacityGlass: 0.46,
  headerIsDark: true,
  headerGradStart: '#121B2E',
  headerGradEnd: '#25395E',
  headerScrimStart: '#50090E1A',
  headerScrimEnd: '#1E090E1A',
  headerInk: '#F2F6FF',
  headerInkSub: '#C2D4F5',
  headerPillBg: '#28E8F0FF',
  headerPillBorder: '#3AA8C4F5',
};

export function getVisualSurface(themeId?: string, isDark?: boolean): VisualSurfacePalette {
  const id = themeId || (AppStorage.get<string>('galleryThemeId') ?? 'sky');
  const dark = isDark !== undefined ? isDark : (AppStorage.get<boolean>('isDarkMode') ?? false);
  if (id === 'paper') {
    return dark ? PAPER_DARK : PAPER_LIGHT;
  }
  if (id === 'celadon') {
    return dark ? CELADON_DARK : CELADON_LIGHT;
  }
  if (id === 'blossom') {
    return dark ? BLOSSOM_DARK : BLOSSOM_LIGHT;
  }
  if (id === 'sage') {
    return dark ? SAGE_DARK : SAGE_LIGHT;
  }
  if (id === 'slate') {
    return dark ? SLATE_DARK : SLATE_LIGHT;
  }
  return dark ? SKY_DARK : SKY_LIGHT;
}

export function getAmbientPalette(themeId?: string): GalleryAmbientPalette {
  const raw = themeId || (AppStorage.get<string>('galleryThemeId') ?? 'sky');
  for (let i = 0; i < GALLERY_AMBIENT_THEMES.length; i++) {
    if (GALLERY_AMBIENT_THEMES[i].id === raw) {
      return GALLERY_AMBIENT_THEMES[i];
    }
  }
  return GALLERY_AMBIENT_THEMES[0];
}

export function isTranslucentCardsActive(): boolean {
  return AppStorage.get<boolean>('translucentCards') ?? false;
}

export function themeHeaderIsDark(themeId?: string, isDark?: boolean): boolean {
  return getVisualSurface(themeId, isDark).headerIsDark;
}

export function themeAmbientAlpha(themeId?: string, isDark?: boolean, translucent?: boolean): number {
  const s = getVisualSurface(themeId, isDark);
  const tr = translucent !== undefined ? translucent : isTranslucentCardsActive();
  return tr ? s.ambientOpacityGlass : s.ambientOpacity;
}

export function themeAccentColor(themeId?: string, isDark?: boolean): string {
  return getVisualSurface(themeId, isDark).accent;
}

export function themeAccentSoftBg(themeId?: string, isDark?: boolean): string {
  return getVisualSurface(themeId, isDark).accentSoft;
}

export function themeCardSurface(themeId?: string, isDark?: boolean, translucent?: boolean): string {
  const s = getVisualSurface(themeId, isDark);
  const tr = translucent !== undefined ? translucent : isTranslucentCardsActive();
  return tr ? s.bgCardGlass : s.bgCardSolid;
}

export function themeCardRim(themeId?: string, isDark?: boolean, translucent?: boolean): string {
  const s = getVisualSurface(themeId, isDark);
  const tr = translucent !== undefined ? translucent : isTranslucentCardsActive();
  return tr ? s.glassBorder : s.solidBorder;
}

export function themeOnShaderInk(themeId?: string, isDark?: boolean): string {
  return getVisualSurface(themeId, isDark).headerInk;
}

export function themeOnShaderSubInk(themeId?: string, isDark?: boolean): string {
  return getVisualSurface(themeId, isDark).headerInkSub;
}

// ---------------------------------------------------------------- Holographic Talent Card Foil Palettes
// Inspired by Honor of Kings: Wanxiangqi (王者万象棋) Talent Cards — metallic gold / theme-matched foil
// rims, prismatic sweeping light ribbons, and ambient aura halos tailored to all 6 themes!

export interface TalentFoilPalette {
  rimStart: string;
  rimMid: string;
  rimEnd: string;
  rimHighlight: string;
  auraGlow: string;
  sheenCore: string;
  sheenEdge: string;
  sparkle: string;
  cardFooterBg: string;
  badgeBg: string;
  badgeInk: string;
}

export function getTalentFoilPalette(themeId?: string, isDark?: boolean): TalentFoilPalette {
  const id = themeId || (AppStorage.get<string>('galleryThemeId') ?? 'sky');
  const dark = isDark !== undefined ? isDark : (AppStorage.get<boolean>('isDarkMode') ?? false);
  if (id === 'blossom') {
    // 丝绒绯红 · 赤金绯焰
    return {
      rimStart: '#FFE0B5',
      rimMid: '#F59E56',
      rimEnd: '#D93B3E',
      rimHighlight: '#FFF4DC',
      auraGlow: dark ? 'rgba(235, 87, 87, 0.42)' : 'rgba(190, 38, 41, 0.34)',
      sheenCore: 'rgba(255, 232, 186, 0.56)',
      sheenEdge: 'rgba(248, 128, 112, 0.22)',
      sparkle: '#FFE4A8',
      cardFooterBg: 'rgba(34, 10, 14, 0.78)',
      badgeBg: 'rgba(245, 180, 96, 0.24)',
      badgeInk: '#FFE5B4',
    };
  }
  if (id === 'celadon') {
    // 雾光玉青 · 翡翠流金
    return {
      rimStart: '#FFF2C6',
      rimMid: '#5EEAD4',
      rimEnd: '#1A937C',
      rimHighlight: '#F0FFFB',
      auraGlow: dark ? 'rgba(59, 196, 170, 0.40)' : 'rgba(22, 123, 104, 0.34)',
      sheenCore: 'rgba(220, 255, 245, 0.56)',
      sheenEdge: 'rgba(248, 224, 150, 0.24)',
      sparkle: '#D9FFF4',
      cardFooterBg: 'rgba(9, 32, 28, 0.78)',
      badgeBg: 'rgba(94, 234, 212, 0.22)',
      badgeInk: '#CCFBF1',
    };
  }
  if (id === 'paper') {
    // 流光宣纸 · 鎏金宣纸
    return {
      rimStart: '#FFF3C4',
      rimMid: '#E6B667',
      rimEnd: '#A66E36',
      rimHighlight: '#FFFBEB',
      auraGlow: dark ? 'rgba(217, 153, 98, 0.42)' : 'rgba(176, 122, 58, 0.32)',
      sheenCore: 'rgba(255, 242, 196, 0.60)',
      sheenEdge: 'rgba(232, 178, 96, 0.26)',
      sparkle: '#FFEAA7',
      cardFooterBg: 'rgba(32, 22, 14, 0.78)',
      badgeBg: 'rgba(230, 182, 103, 0.26)',
      badgeInk: '#FFF0C2',
    };
  }
  if (id === 'sage') {
    // 树影年轮 · 琥珀森金
    return {
      rimStart: '#FFF0BA',
      rimMid: '#B8D49E',
      rimEnd: '#4E7557',
      rimHighlight: '#FAFFF2',
      auraGlow: dark ? 'rgba(116, 168, 129, 0.38)' : 'rgba(78, 110, 86, 0.30)',
      sheenCore: 'rgba(252, 242, 194, 0.56)',
      sheenEdge: 'rgba(164, 206, 156, 0.24)',
      sparkle: '#F7E7A9',
      cardFooterBg: 'rgba(18, 28, 20, 0.78)',
      badgeBg: 'rgba(184, 212, 158, 0.24)',
      badgeInk: '#EAF6DC',
    };
  }
  if (id === 'slate') {
    // 月光石板 · 星月银铂
    return {
      rimStart: '#F2F6FF',
      rimMid: '#A5B8FF',
      rimEnd: '#5D72B8',
      rimHighlight: '#FFFFFF',
      auraGlow: dark ? 'rgba(127, 168, 248, 0.42)' : 'rgba(65, 92, 152, 0.34)',
      sheenCore: 'rgba(232, 240, 255, 0.60)',
      sheenEdge: 'rgba(186, 174, 255, 0.26)',
      sparkle: '#E2EAFF',
      cardFooterBg: 'rgba(14, 20, 36, 0.78)',
      badgeBg: 'rgba(165, 184, 255, 0.24)',
      badgeInk: '#E4ECFF',
    };
  }
  // 晴空纯净 · 晴空幻彩金蓝
  return {
    rimStart: '#FFF2C8',
    rimMid: '#68ACFF',
    rimEnd: '#1E63E9',
    rimHighlight: '#F5FAFF',
    auraGlow: dark ? 'rgba(74, 140, 255, 0.42)' : 'rgba(10, 89, 247, 0.28)',
    sheenCore: 'rgba(255, 246, 214, 0.56)',
    sheenEdge: 'rgba(128, 188, 255, 0.26)',
    sparkle: '#FFE8A3',
    cardFooterBg: 'rgba(12, 20, 38, 0.76)',
    badgeBg: 'rgba(104, 172, 255, 0.24)',
    badgeInk: '#E0F0FF',
  };
}

// Legacy exports kept intact for backward compatibility across components
export const PAPER_BG_BASE: string = '#F7F2E9';
export const PAPER_BG_TOP: string = '#FAF6EE';
export const PAPER_BG_BOTTOM: string = '#F1E8DA';
export const PAPER_CARD_BG: string = 'rgba(255, 253, 249, 0.90)';
export const PAPER_CARD_SOLID: string = '#FFFDF9';
export const PAPER_INPUT_BG: string = 'rgba(235, 224, 206, 0.52)';
export const PAPER_PILL_BG: string = 'rgba(232, 221, 203, 0.66)';
export const PAPER_BORDER: string = 'rgba(158, 134, 107, 0.22)';
export const PAPER_DIVIDER: string = 'rgba(158, 134, 107, 0.16)';
export const PAPER_SHADOW: string = 'rgba(120, 96, 68, 0.09)';
export const PAPER_SHADOW_FLOAT: string = 'rgba(110, 84, 56, 0.14)';
export const PAPER_TEXT_PRIMARY: string = '#241D17';
export const PAPER_TEXT_SECONDARY: string = '#6B5D50';
export const PAPER_TEXT_TERTIARY: string = '#9B8D7F';
export const PAPER_DOCK_MASK: string = '#CCF7F2E9';
export const PAPER_CAPSULE_BG: string = 'rgba(255, 251, 244, 0.90)';

export function themeBaseBg(_paper?: boolean, themeId?: string, isDark?: boolean): ResourceColor {
  return getVisualSurface(themeId, isDark).bgPage;
}

export function themeDockMask(_paper?: boolean, themeId?: string, isDark?: boolean): string {
  return getVisualSurface(themeId, isDark).dockMask;
}

export function themeBorderColor(_paper?: boolean, themeId?: string, isDark?: boolean, translucent?: boolean): string {
  return themeCardRim(themeId, isDark, translucent);
}

export function themeCardBg(_paper?: boolean, themeId?: string, isDark?: boolean, translucent?: boolean): ResourceColor {
  return themeCardSurface(themeId, isDark, translucent);
}

export function themeInputBg(_paper?: boolean, themeId?: string, isDark?: boolean, translucent?: boolean): ResourceColor {
  const s = getVisualSurface(themeId, isDark);
  const tr = translucent !== undefined ? translucent : isTranslucentCardsActive();
  return tr ? s.inputBgGlass : s.inputBg;
}

export function themePillBg(_paper?: boolean, themeId?: string, isDark?: boolean, translucent?: boolean): ResourceColor {
  const s = getVisualSurface(themeId, isDark);
  const tr = translucent !== undefined ? translucent : isTranslucentCardsActive();
  return tr ? s.pillBgGlass : s.pillBg;
}

export function themeDividerColor(_paper?: boolean, themeId?: string, isDark?: boolean): ResourceColor {
  return getVisualSurface(themeId, isDark).divider;
}

export function themeTextPrimary(_paper?: boolean, themeId?: string, isDark?: boolean): ResourceColor {
  return getVisualSurface(themeId, isDark).textPrimary;
}

export function themeTextSecondary(_paper?: boolean, themeId?: string, isDark?: boolean): ResourceColor {
  return getVisualSurface(themeId, isDark).textSecondary;
}

export function themeTextTertiary(_paper?: boolean, themeId?: string, isDark?: boolean): ResourceColor {
  return getVisualSurface(themeId, isDark).textTertiary;
}

export function themeCardShadow(isDark: boolean, _paper?: boolean, themeId?: string): string {
  return getVisualSurface(themeId, isDark).shadow;
}

// ---------------------------------------------------------------- Native API 26 Liquid Glass Materials

let cachedImmersiveSupport: boolean | null = null;

export function isImmersiveGlassSupported(): boolean {
  if (cachedImmersiveSupport !== null) {
    return cachedImmersiveSupport;
  }
  try {
    cachedImmersiveSupport = uiMaterial.isImmersiveMaterialSupported();
  } catch {
    cachedImmersiveSupport = false;
  }
  return cachedImmersiveSupport;
}

/** Translucent floating pill / dock / capsule with real refraction, elastic press, and specular light. */
export function glassFloatingCapsule(
  interactive: boolean = true,
  paperTheme: boolean = false,
  colorInvert: boolean = false
): uiMaterial.ImmersiveMaterial {
  const tint = paperTheme ? (getAmbientPalette().glassTint || 'rgba(255, 250, 240, 0.38)') : undefined;
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: tint,
    colorInvert: colorInvert,
    applyShadow: true,
    interactive: interactive,
    lightEffect: interactive ? { color: Color.White } : null,
  });
}

/** Ultra-thin optical glass lens for dark media overlays (Roam action rail, badges, lens sliders). */
export function glassUltraThinLens(
  interactive: boolean = true,
  colorInvert: boolean = false,
  tint?: ResourceColor
): uiMaterial.ImmersiveMaterial {
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
    materialColor: tint,
    colorInvert: colorInvert,
    applyShadow: true,
    interactive: interactive,
    lightEffect: interactive ? { color: Color.White } : null,
  });
}

/** Thick frosted glass surface for bindSheet drawers (Manual Input, Tag Sheet, Roam Comments, Storage). */
export function glassSheetSurface(paperTheme: boolean = false): uiMaterial.ImmersiveMaterial {
  const isDark = AppStorage.get<boolean>('isDarkMode') ?? false;
  const tint = !isDark && paperTheme ? (getAmbientPalette().sheetTint || 'rgba(250, 245, 236, 0.66)') : undefined;
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THICK,
    materialColor: tint,
    applyShadow: true,
    interactive: false,
  });
}

/** Translucent semantic glass toast so background colors softly refract beneath the notification. */
export function glassToastSurface(kind: ToastKind): uiMaterial.ImmersiveMaterial {
  let tint = 'rgba(24, 30, 42, 0.78)';
  if (kind === 'success') {
    tint = 'rgba(6, 95, 70, 0.78)';
  } else if (kind === 'error') {
    tint = 'rgba(153, 27, 27, 0.80)';
  } else if (kind === 'warning') {
    tint = 'rgba(146, 64, 14, 0.80)';
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: tint,
    applyShadow: true,
    interactive: true,
    lightEffect: { color: Color.White },
  });
}

// ---------------------------------------------------------------- iOS-Inspired Adaptive Tag Colors

export interface TagPresetColor {
  name: string;
  hex: string;
}

export const TAG_COLOR_PRESETS: TagPresetColor[] = [
  { name: '绯红', hex: '#EF4444' },
  { name: '暖橘', hex: '#F97316' },
  { name: '琥珀', hex: '#EAB308' },
  { name: '松绿', hex: '#10B981' },
  { name: '天青', hex: '#06B6D4' },
  { name: '钴蓝', hex: '#0A59F7' },
  { name: '鸢尾', hex: '#8B5CF6' },
  { name: '暖灰', hex: '#64748B' },
];

function parseHexRgb(hex: string): [number, number, number] {
  const clean = (hex || '').trim().replace(/^#/, '');
  if (clean.length === 8) {
    const r = parseInt(clean.slice(2, 4), 16);
    const g = parseInt(clean.slice(4, 6), 16);
    const b = parseInt(clean.slice(6, 8), 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  if (clean.length === 6) {
    const r = parseInt(clean.slice(0, 2), 16);
    const g = parseInt(clean.slice(2, 4), 16);
    const b = parseInt(clean.slice(4, 6), 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  if (clean.length === 3) {
    const r = parseInt(clean[0] + clean[0], 16);
    const g = parseInt(clean[1] + clean[1], 16);
    const b = parseInt(clean[2] + clean[2], 16);
    if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
      return [r, g, b];
    }
  }
  return [10, 89, 247];
}

export function normalizeTagHex(raw: string): string {
  const rgb = parseHexRgb(raw);
  const h = (n: number): string => Math.max(0, Math.min(255, Math.round(n))).toString(16).padStart(2, '0').toUpperCase();
  return `#${h(rgb[0])}${h(rgb[1])}${h(rgb[2])}`;
}

export function tagSoftBg(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${isDark ? 0.24 : 0.13})`;
}

export function tagBorderRim(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${isDark ? 0.45 : 0.28})`;
}

export function tagReadableText(hex: string, isDark: boolean): string {
  const rgb = parseHexRgb(hex);
  const lum = (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
  if (isDark) {
    if (lum < 0.48) {
      const lift = (v: number): number => Math.min(255, Math.round(v + (255 - v) * 0.48));
      return `rgb(${lift(rgb[0])},${lift(rgb[1])},${lift(rgb[2])})`;
    }
    return `rgb(${rgb[0]},${rgb[1]},${rgb[2]})`;
  }
  if (lum > 0.68) {
    const dim = (v: number): number => Math.max(0, Math.round(v * 0.62));
    return `rgb(${dim(rgb[0])},${dim(rgb[1])},${dim(rgb[2])})`;
  }
  return `rgb(${rgb[0]},${rgb[1]},${rgb[2]})`;
}

export function tagSolidFg(hex: string): string {
  const rgb = parseHexRgb(hex);
  const lum = (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
  return lum > 0.68 ? '#18181B' : '#FFFFFF';
}

// ---------------------------------------------------------------- 120Hz Spring Physics Presets

export const SPRING_CARD_PRESS: ICurve = curves.interpolatingSpring(0, 1, 360, 32);
export const LINEAR_CARD_PRESS: ICurve = curves.interpolatingSpring(0, 1, 440, 42);

export const SPRING_CARD_RELEASE: ICurve = curves.interpolatingSpring(2.0, 1, 235, 16.5);
export const LINEAR_CARD_RELEASE: ICurve = curves.interpolatingSpring(0, 1, 340, 37);

export const SPRING_SWIPE_PAGE: ICurve = curves.interpolatingSpring(0, 1, 245, 27);
export const LINEAR_SWIPE_PAGE: ICurve = curves.interpolatingSpring(0, 1, 360, 38);

export const SPRING_SWIPE_FEED: ICurve = curves.interpolatingSpring(0, 1, 255, 28);
export const LINEAR_SWIPE_FEED: ICurve = curves.interpolatingSpring(0, 1, 380, 39);

export const SPRING_LENS_GLIDE: ICurve = curves.interpolatingSpring(6, 1, 238, 17);
export const LINEAR_LENS_GLIDE: ICurve = curves.responsiveSpringMotion(0.20, 1.0);

export const SPRING_HEART_BURST: ICurve = curves.springMotion(0.32, 0.58);
export const SPRING_DISMISS_BACK: ICurve = curves.responsiveSpringMotion(0.24, 0.90);

export const SPRING_POP_IN: ICurve = curves.interpolatingSpring(5, 1, 225, 16);
export const LINEAR_POP_IN: ICurve = curves.responsiveSpringMotion(0.18, 1.0);

export const SPRING_SHEET_ENTER: ICurve = curves.interpolatingSpring(5, 1, 225, 16);
export const LINEAR_SHEET_ENTER: ICurve = curves.responsiveSpringMotion(0.20, 1.0);

export const SPRING_SHEET_EXIT: ICurve = curves.springMotion(0.20, 0.96);
export const LINEAR_SHEET_EXIT: ICurve = curves.responsiveSpringMotion(0.17, 1.0);

export const SPRING_CHIP_BOUNCE: ICurve = curves.springMotion(0.26, 0.70);
export const SPRING_SPLASH_REVEAL: ICurve = curves.springMotion(0.42, 0.86);

export function isLinearMotion(style?: string): boolean {
  const s = style || (AppStorage.get<string>('motionStyle') ?? 'bouncy');
  return s === 'linear';
}

export function activeCardPressCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_CARD_PRESS : SPRING_CARD_PRESS;
}

export function activeCardReleaseCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_CARD_RELEASE : SPRING_CARD_RELEASE;
}

export function activeSwipePageCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SWIPE_PAGE : SPRING_SWIPE_PAGE;
}

export function activeSwipeFeedCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SWIPE_FEED : SPRING_SWIPE_FEED;
}

export function activeLensGlideCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_LENS_GLIDE : SPRING_LENS_GLIDE;
}

export function activePopCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_POP_IN : SPRING_POP_IN;
}

export function activeSheetEnterCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER;
}

export function activeSheetExitCurve(style?: MotionSpringStyle | string): ICurve {
  return isLinearMotion(style) ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT;
}

export function springModalTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: linear ? 0.96 : 0.94, y: linear ? 0.96 : 0.94 }))
      .animation({ curve: linear ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

export function springSheetSlideUpTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: linear ? LINEAR_SHEET_ENTER : SPRING_SHEET_ENTER }),
    TransitionEffect.move(TransitionEdge.BOTTOM)
      .combine(TransitionEffect.OPACITY)
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

export function springToastTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -20 }))
      .combine(TransitionEffect.scale({ x: linear ? 0.96 : 0.92, y: linear ? 0.96 : 0.92 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -12 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

export function springToolbarTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -8 }))
      .combine(TransitionEffect.scale({ x: 0.98, y: 0.98 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -6 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}

export function springBadgeTransition(style?: MotionSpringStyle | string): TransitionEffect {
  const linear = isLinearMotion(style);
  return TransitionEffect.asymmetric(
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: linear ? 0.85 : 0.74, y: linear ? 0.85 : 0.74 }))
      .animation({ curve: linear ? LINEAR_POP_IN : SPRING_POP_IN }),
    TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.88, y: 0.88 }))
      .animation({ curve: linear ? LINEAR_SHEET_EXIT : SPRING_SHEET_EXIT })
  );
}
