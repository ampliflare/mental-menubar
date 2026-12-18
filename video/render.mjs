// Renders the launch video in both sizes into out/.
//
//   npm run render             # the two videos
//   npm run render -- --stills # one frame of each scene, to check the layout
//
// Uses this Mac's Chrome when it is there, so nothing is downloaded.
import { bundle } from '@remotion/bundler'
import { renderMedia, renderStill, selectComposition } from '@remotion/renderer'
import { existsSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

const here = import.meta.dirname
const stills = process.argv.includes('--stills')
const out = join(here, 'out')
mkdirSync(out, { recursive: true })

if (!existsSync(join(here, 'public/media/demo.mp4'))) {
  console.error('Put the recording at public/media/demo.mp4 first.')
  process.exit(1)
}

const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
const browser = existsSync(chrome)
  ? { browserExecutable: chrome, chromeMode: 'chrome-for-testing' }
  : {}

const serveUrl = await bundle({ entryPoint: join(here, 'src/index.ts') })

for (const id of ['launch-landscape', 'launch-portrait']) {
  const composition = await selectComposition({ serveUrl, id, ...browser })
  if (stills) {
    // Root passes Launch's still frames along as props.
    const frames = composition.props.stills
    for (const [i, frame] of frames.entries()) {
      const output = join(out, `${id}-${i + 1}.png`)
      await renderStill({ serveUrl, composition, frame, output, ...browser })
      console.log(output)
    }
    continue
  }
  const output = join(out, `mental-menubar-${id.replace('launch-', '')}.mp4`)
  await renderMedia({
    serveUrl,
    composition,
    codec: 'h264',
    crf: 18,
    pixelFormat: 'yuv420p',
    colorSpace: 'bt709',
    outputLocation: output,
    onProgress: ({ progress }) =>
      process.stdout.write(`\r${id} ${Math.round(progress * 100)}%`),
    ...browser,
  })
  console.log(`\n${output}`)
}
