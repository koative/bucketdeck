import type { Kind } from './bucket';

/** The kinds' colours: the icon's coral, violet and amber cards first, then the app's teal and blue. One set for the blue grounds, one for the pale. */
export const onBlue: Record<Kind, string> = {
  video: '#ff766e', image: '#d0bcff', audio: '#ffb61f', archive: '#6fe3cf', document: '#ffffff', other: '#c3d5f8',
};
export const onPale: Record<Kind, string> = {
  video: '#f4544d', image: '#7d45f5', audio: '#f79d00', archive: '#00827b', document: '#1160ea', other: '#7088b4',
};
export const ground = { blue: '#1160ea', deep: '#08215a', pale: '#e8f0ff' };
/** Which ground each chapter stands on. */
export const chapterGround = ['blue', 'deep', 'blue', 'pale', 'pale', 'pale', 'blue', 'blue'] as const;
export const hiddenColor = '#d8420f';
