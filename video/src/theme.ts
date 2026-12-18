// Ampliflare's look, from the homepage's global.css: a warm off-white
// ground, dark brown text, the orange accent, Bricolage Grotesque for
// headlines and Figtree for text. Graphite is Mental Menubar's own colour.
import { continueRender, delayRender, staticFile } from 'remotion'

export const color = {
  ground: '#faf8f4',
  surface: '#ffffff',
  surface2: '#f3efe8',
  line: 'rgba(70, 45, 20, 0.12)',
  text: '#221c17',
  muted: '#6b6058',
  accent: '#d9611c',
  accentSoft: '#fbe3cd',
  graphite: '#2a2a2e',
  graphiteHi: '#55555b',
}

export const font = {
  display: '"Bricolage Grotesque", ui-sans-serif, system-ui, sans-serif',
  sans: '"Figtree", ui-sans-serif, system-ui, sans-serif',
  mono: '"SF Mono", Menlo, ui-monospace, monospace',
}

export const shadow =
  '0 2px 4px rgba(70, 45, 20, 0.08), 0 24px 60px rgba(70, 45, 20, 0.16)'

const faces = [
  new FontFace(
    'Bricolage Grotesque',
    `url(${staticFile('fonts/bricolage-grotesque-latin-wght-normal.woff2')}) format('woff2')`,
    { weight: '200 800' },
  ),
  new FontFace(
    'Figtree',
    `url(${staticFile('fonts/figtree-latin-wght-normal.woff2')}) format('woff2')`,
    { weight: '300 900' },
  ),
]
const waiting = delayRender('Loading fonts')
Promise.all(faces.map((face) => face.load()))
  .then((loaded) => {
    for (const face of loaded) document.fonts.add(face)
    continueRender(waiting)
  })
  .catch((err) => {
    console.error(err)
    continueRender(waiting)
  })
