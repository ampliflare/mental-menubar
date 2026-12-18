import { Composition } from 'remotion'
import { FPS, Launch, durationInFrames, stillFrames } from './Launch'

export const Root = () => (
  <>
    <Composition
      id="launch-landscape"
      component={Launch}
      durationInFrames={durationInFrames}
      fps={FPS}
      defaultProps={{ stills: stillFrames }}
      width={1920}
      height={1080}
    />
    <Composition
      id="launch-portrait"
      component={Launch}
      durationInFrames={durationInFrames}
      fps={FPS}
      defaultProps={{ stills: stillFrames }}
      width={1080}
      height={1350}
    />
  </>
)
