// The launch video, scene by scene. Shot times are seconds into the
// recording in public/media/demo.mp4; cameras are fractions of its width.
import { TransitionSeries, linearTiming, springTiming } from '@remotion/transitions'
import { fade } from '@remotion/transitions/fade'
import { slide } from '@remotion/transitions/slide'
import { Fragment, type ReactNode } from 'react'
import { useVideoConfig } from 'remotion'
import { Hook, Intro, Outro, Points, Shot } from './scenes'
import './theme'

export const FPS = 30
const T = 15

type Scene = { seconds: number; enter?: 'fade' | 'slide'; node: ReactNode }

const scenes: Scene[] = [
  { seconds: 3.2, node: <Hook /> },
  { seconds: 2.6, enter: 'fade', node: <Intro /> },
  {
    seconds: 4,
    enter: 'slide',
    node: (
      <Shot
        from={11.2}
        seconds={4}
        start={{ x: 0.5, w: 0.62 }}
        end={{ x: 0.5, w: 0.46 }}
        lead="Press"
        keys={['⌃', '⌥', '⌘', 'B']}
      />
    ),
  },
  {
    seconds: 3.6,
    enter: 'slide',
    node: (
      <Shot
        from={23.8}
        seconds={3.6}
        start={{ x: 0.72, w: 0.6 }}
        end={{ x: 0.8, w: 0.44 }}
        lead="Or click the icon."
      />
    ),
  },
  {
    seconds: 4.4,
    enter: 'slide',
    node: (
      <Shot
        from={30.2}
        seconds={4.4}
        start={{ x: 0.76, w: 0.5 }}
        end={{ x: 0.66, w: 0.42 }}
        lead="Click an item."
        accent="It opens below the notch."
      />
    ),
  },
  {
    seconds: 4.2,
    enter: 'slide',
    node: (
      <Shot
        from={46.8}
        seconds={4.2}
        start={{ x: 0.72, w: 0.6 }}
        end={{ x: 0.62, w: 0.5 }}
        lead="Even with"
        accent="auto-hide on."
      />
    ),
  },
  { seconds: 2.8, enter: 'fade', node: <Points /> },
  { seconds: 4, enter: 'fade', node: <Outro /> },
]

export const durationInFrames = Math.round(
  scenes.reduce((sum, s) => sum + s.seconds * FPS, 0) -
    scenes.filter((s) => s.enter).length * T,
)

export const Launch = () => {
  const { width } = useVideoConfig()
  return (
    <TransitionSeries>
      {scenes.map((s, i) => (
        <Fragment key={i}>
          {s.enter ? (
            <TransitionSeries.Transition
              presentation={
                s.enter === 'slide'
                  ? slide({ direction: 'from-right' })
                  : fade()
              }
              timing={
                s.enter === 'slide'
                  ? springTiming({ config: { damping: 200 }, durationInFrames: T })
                  : linearTiming({ durationInFrames: T })
              }
            />
          ) : null}
          <TransitionSeries.Sequence
            durationInFrames={Math.round(s.seconds * FPS)}
            name={`${i + 1} ${width}`}
          >
            {s.node}
          </TransitionSeries.Sequence>
        </Fragment>
      ))}
    </TransitionSeries>
  )
}

// The middle of each scene, for stills.
export const stillFrames = (() => {
  const out: number[] = []
  let at = 0
  for (const s of scenes) {
    if (s.enter) at -= T
    out.push(Math.round(at + s.seconds * FPS * 0.75))
    at += Math.round(s.seconds * FPS)
  }
  return out
})()
