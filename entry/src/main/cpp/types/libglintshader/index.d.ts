export const attachSurface: (
  surfaceId: string,
  themeCode: number,
  isDark: boolean,
  phaseOffset: number,
  paused: boolean
) => void;

export const resizeSurface: (
  surfaceId: string,
  width: number,
  height: number
) => void;

export const updateSurface: (
  surfaceId: string,
  themeCode: number,
  isDark: boolean,
  paused: boolean
) => void;

export const detachSurface: (surfaceId: string) => void;

export const attachShatterSurface: (surfaceId: string) => void;

export const triggerShatter: (
  surfaceId: string,
  themeCode: number,
  dir: number,
  cardMinX: number,
  cardMinY: number,
  cardMaxX: number,
  cardMaxY: number,
  durationSec: number,
  pixels?: ArrayBuffer,
  texW?: number,
  texH?: number
) => void;
