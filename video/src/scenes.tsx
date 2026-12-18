// The scenes of the launch video. Each fills the frame and reads the frame's
// size, so the same scene works in landscape and in portrait.
import type { ReactNode } from 'react'
import {
  AbsoluteFill,
  Easing,
  Img,
  OffthreadVideo,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion'
import { color, font, shadow } from './theme'

// The recording: 3324 by 2160, the whole MacBook screen.
export const SOURCE = { file: 'media/demo.mp4', width: 3324, height: 2160 }

const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const

// Rises and fades in, `delay` frames into the scene.
const useRise = (delay = 0) => {
  const frame = useCurrentFrame()
  const { fps } = useVideoConfig()
  const s = spring({ frame: frame - delay, fps, config: { damping: 200 } })
  return { opacity: s, transform: `translateY(${(1 - s) * 30}px)` }
}

const Ground = ({ children }: { children: ReactNode }) => (
  <AbsoluteFill
    style={{
      background: color.ground,
      fontFamily: font.sans,
      color: color.text,
    }}
  >
    {children}
  </AbsoluteFill>
)

// A headline: the first part in ink, the second in the accent.
const Headline = ({
  lead,
  accent,
  size,
  delay = 0,
}: {
  lead: ReactNode
  accent?: ReactNode
  size: number
  delay?: number
}) => {
  const a = useRise(delay)
  const b = useRise(delay + 6)
  return (
    <div
      style={{
        fontFamily: font.display,
        fontWeight: 700,
        fontSize: size,
        lineHeight: 1.05,
        letterSpacing: '-0.02em',
        textAlign: 'center',
      }}
    >
      <div style={a}>{lead}</div>
      {accent ? <div style={{ ...b, color: color.accent }}>{accent}</div> : null}
    </div>
  )
}

// ---------------------------------------------------------------------------
// The hook: a menu bar slides its icons under the notch, and three drops
// leak out of it, as in the logo.

const glyphs = [
  'M0,-12 A12,12 0 1 1 -0.1,-12 Z',
  'M-11,-11 H11 V11 H-11 Z',
  'M0,-13 L12,10 H-12 Z',
  'M-13,6 H-7 V12 H-13 Z M-3,-2 H3 V12 H-3 Z M7,-10 H13 V12 H7 Z',
  'M-12,-4 A12,12 0 0 1 12,-4 L8,0 A7,7 0 0 0 -8,0 Z M-4,4 A4,4 0 1 1 4,4 A4,4 0 1 1 -4,4 Z',
  'M-13,-7 H10 V7 H-13 Z M10,-3 H13 V3 H10 Z',
  'M0,-12 L3,-4 L12,-4 L5,2 L8,11 L0,5 L-8,11 L-5,2 L-12,-4 L-3,-4 Z',
  'M-12,0 A12,12 0 0 1 12,0 A12,12 0 0 1 -12,0 Z M-4,0 A4,4 0 1 0 4,0 A4,4 0 1 0 -4,0 Z',
  'M-10,-12 H10 V12 H-10 Z M-6,-8 V8 H6 V-8 Z',
  'M-12,-2 H12 V2 H-12 Z M-2,-12 H2 V12 H-2 Z',
]

const drop = (cx: number, cy: number, r: number) =>
  `M${cx},${cy - r * 2} C${cx - r * 0.4},${cy - r} ${cx - r},${cy - r * 0.4} ${cx - r},${cy + r * 0.2} A${r},${r} 0 0 0 ${cx + r},${cy + r * 0.2} C${cx + r},${cy - r * 0.4} ${cx + r * 0.4},${cy - r} ${cx},${cy - r * 2} Z`

export const Hook = () => {
  const frame = useCurrentFrame()
  const { width, height, fps } = useVideoConfig()
  const portrait = height > width
  const barW = width * (portrait ? 0.94 : 0.8)
  const barH = 64
  const notchW = 230
  const notchH = 46
  const shift = interpolate(frame, [0, 70], [0, barW * 0.32], {
    ...clamp,
    easing: Easing.inOut(Easing.cubic),
  })
  const enter = spring({ frame, fps, config: { damping: 200 } })
  return (
    <Ground>
      <AbsoluteFill
        style={{
          alignItems: 'center',
          justifyContent: 'center',
          gap: portrait ? 90 : 70,
        }}
      >
        <svg
          width={barW}
          height={260}
          viewBox={`${-barW / 2} 0 ${barW} 260`}
          style={{ opacity: enter, overflow: 'visible' }}
        >
          <defs>
            <clipPath id="bar">
              <rect x={-barW / 2} y={0} width={barW} height={barH} rx={18} />
            </clipPath>
          </defs>
          <rect
            x={-barW / 2}
            y={0}
            width={barW}
            height={barH}
            rx={18}
            fill={color.graphite}
          />
          <g clipPath="url(#bar)">
            {glyphs.map((d, i) => {
              const x = notchW / 2 + 70 + i * 72 - shift
              return (
                <path
                  key={i}
                  d={d}
                  transform={`translate(${x}, ${barH / 2})`}
                  fill="#f4f4f5"
                  opacity={0.92}
                />
              )
            })}
            <path
              d="M-140,22 H-260 M-300,22 H-380"
              stroke="#f4f4f5"
              strokeWidth={10}
              strokeLinecap="round"
              opacity={0.5}
            />
          </g>
          <path
            d={`M${-notchW / 2 - 12},0 Q${-notchW / 2},0 ${-notchW / 2},12 V${notchH - 16} Q${-notchW / 2},${notchH} ${-notchW / 2 + 16},${notchH} H${notchW / 2 - 16} Q${notchW / 2},${notchH} ${notchW / 2},${notchH - 16} V12 Q${notchW / 2},0 ${notchW / 2 + 12},0 Z`}
            fill="#000"
          />
          {[
            [0, 0, 15],
            [-46, 10, 11],
            [46, 10, 11],
          ].map(([dx, d, r], i) => {
            const t = frame - 58 - d
            const y = notchH + 20 + Math.max(0, t) ** 2 * 0.12
            const o = interpolate(t, [0, 6, 40, 52], [0, 1, 1, 0], clamp)
            return (
              <path key={i} d={drop(dx, y, r)} fill={color.accent} opacity={o} />
            )
          })}
        </svg>
        <Headline
          lead="Your notch is"
          accent="hiding things."
          size={portrait ? 104 : 120}
          delay={8}
        />
      </AbsoluteFill>
    </Ground>
  )
}

// ---------------------------------------------------------------------------

export const Intro = () => {
  const frame = useCurrentFrame()
  const { fps, height, width } = useVideoConfig()
  const portrait = height > width
  const pop = spring({ frame, fps, config: { damping: 12, stiffness: 120 } })
  const icon = portrait ? 280 : 300
  return (
    <Ground>
      <AbsoluteFill
        style={{ alignItems: 'center', justifyContent: 'center', gap: 36 }}
      >
        <Img
          src={staticFile('app-icon.svg')}
          style={{
            width: icon,
            height: icon,
            transform: `scale(${pop}) rotate(${(1 - pop) * -12}deg)`,
            filter: 'drop-shadow(0 24px 40px rgba(34, 28, 23, 0.25))',
          }}
        />
        <Headline lead="Mental Menubar" size={portrait ? 104 : 116} delay={6} />
        <div
          style={{
            ...useRise(14),
            fontSize: portrait ? 40 : 44,
            color: color.muted,
            textAlign: 'center',
            maxWidth: width * 0.8,
          }}
        >
          Every menu bar item the notch hides, one click away.
        </div>
      </AbsoluteFill>
    </Ground>
  )
}

// ---------------------------------------------------------------------------
// A piece of the recording, framed like a window, with a camera that pans
// and zooms over the top of the screen. The camera is a centre `x` and a
// width `w`, both as fractions of the screen; its top is the screen's top.

export type Camera = { x: number; w: number }

const Keys = ({ keys, delay }: { keys: string[]; delay: number }) => {
  const frame = useCurrentFrame()
  const { fps } = useVideoConfig()
  return (
    <span style={{ display: 'inline-flex', gap: 14, verticalAlign: 'middle' }}>
      {keys.map((k, i) => {
        const s = spring({
          frame: frame - delay - i * 4,
          fps,
          config: { damping: 11, stiffness: 160 },
        })
        const press = interpolate(
          frame,
          [delay + 26, delay + 30, delay + 36],
          [0, 1, 0],
          clamp,
        )
        return (
          <span
            key={k}
            style={{
              display: 'inline-grid',
              placeItems: 'center',
              minWidth: 92,
              height: 92,
              padding: '0 18px',
              borderRadius: 20,
              background: color.surface,
              border: `2px solid ${color.line}`,
              boxShadow: `0 ${8 - press * 6}px 0 ${color.surface2}, 0 12px 30px rgba(70,45,20,0.12)`,
              transform: `scale(${s}) translateY(${press * 6}px)`,
              fontFamily: font.sans,
              fontWeight: 600,
              fontSize: 54,
              color: press > 0.3 ? color.accent : color.text,
            }}
          >
            {k}
          </span>
        )
      })}
    </span>
  )
}

export const Shot = ({
  from,
  seconds,
  start,
  end,
  lead,
  accent,
  keys,
}: {
  from: number
  seconds: number
  start: Camera
  end: Camera
  lead: ReactNode
  accent?: ReactNode
  keys?: string[]
}) => {
  const frame = useCurrentFrame()
  const { fps, width, height } = useVideoConfig()
  const portrait = height > width
  const boxW = width * (portrait ? 0.92 : 0.8)
  const boxH = portrait ? height * 0.6 : height * 0.68
  const t = interpolate(frame, [0, seconds * fps], [0, 1], {
    ...clamp,
    easing: Easing.inOut(Easing.cubic),
  })
  // Keep the camera above the captions burned into the recording's bottom.
  const maxH = 0.8
  const fit = (w: number) =>
    Math.min(w, (maxH * SOURCE.height * boxW) / (boxH * SOURCE.width))
  const w = fit(start.w + (end.w - start.w) * t)
  const cx = start.x + (end.x - start.x) * t
  const left = Math.min(Math.max(cx - w / 2, 0), 1 - w)
  const scale = boxW / (w * SOURCE.width)
  const enter = spring({ frame, fps, config: { damping: 200 } })
  return (
    <Ground>
      <AbsoluteFill
        style={{
          alignItems: 'center',
          justifyContent: 'center',
          gap: portrait ? 56 : 44,
        }}
      >
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 28,
            flexWrap: 'wrap',
            justifyContent: 'center',
            maxWidth: width * 0.9,
          }}
        >
          <Headline lead={lead} accent={accent} size={portrait ? 76 : 76} />
          {keys ? <Keys keys={keys} delay={4} /> : null}
        </div>
        <div
          style={{
            width: boxW,
            height: boxH,
            borderRadius: 28,
            overflow: 'hidden',
            position: 'relative',
            background: '#000',
            boxShadow: shadow,
            transform: `translateY(${(1 - enter) * 40}px) scale(${0.96 + enter * 0.04})`,
            opacity: enter,
          }}
        >
          <OffthreadVideo
            src={staticFile(SOURCE.file)}
            trimBefore={Math.round(from * fps)}
            muted
            style={{
              position: 'absolute',
              left: -left * SOURCE.width * scale,
              top: 0,
              width: SOURCE.width * scale,
              height: SOURCE.height * scale,
              maxWidth: 'none',
            }}
          />
        </div>
      </AbsoluteFill>
    </Ground>
  )
}

// ---------------------------------------------------------------------------

const points = ['Free', 'Open source', 'No subscription', 'Never goes online']

export const Points = () => {
  const frame = useCurrentFrame()
  const { fps, width, height } = useVideoConfig()
  const portrait = height > width
  return (
    <Ground>
      <AbsoluteFill
        style={{
          alignItems: 'center',
          justifyContent: 'center',
          gap: 26,
          flexDirection: portrait ? 'column' : 'row',
          flexWrap: 'wrap',
          padding: '0 80px',
        }}
      >
        {points.map((p, i) => {
          const s = spring({
            frame: frame - i * 7,
            fps,
            config: { damping: 12, stiffness: 140 },
          })
          return (
            <div
              key={p}
              style={{
                transform: `scale(${s})`,
                padding: portrait ? '26px 44px' : '22px 36px',
                borderRadius: 999,
                background: i === 0 ? color.accent : color.surface,
                color: i === 0 ? '#fff' : color.text,
                border: i === 0 ? 'none' : `2px solid ${color.line}`,
                boxShadow: shadow,
                fontFamily: font.display,
                fontWeight: 700,
                fontSize: portrait ? 64 : 54,
                letterSpacing: '-0.01em',
                whiteSpace: 'nowrap',
              }}
            >
              {p}
            </div>
          )
        })}
      </AbsoluteFill>
    </Ground>
  )
}

// ---------------------------------------------------------------------------

export const Outro = () => {
  const frame = useCurrentFrame()
  const { fps, width, height } = useVideoConfig()
  const portrait = height > width
  const pop = spring({ frame, fps, config: { damping: 14 } })
  const url = useRise(16)
  const by = useRise(24)
  return (
    <Ground>
      <AbsoluteFill
        style={{ alignItems: 'center', justifyContent: 'center', gap: 34 }}
      >
        <Img
          src={staticFile('app-icon.svg')}
          style={{
            width: 220,
            height: 220,
            transform: `scale(${pop})`,
            filter: 'drop-shadow(0 20px 34px rgba(34, 28, 23, 0.22))',
          }}
        />
        <Headline
          lead="Mental Menubar"
          accent="Free for your Mac."
          size={portrait ? 92 : 104}
          delay={6}
        />
        <div
          style={{
            ...url,
            marginTop: 10,
            padding: '20px 36px',
            borderRadius: 18,
            background: color.surface,
            border: `2px solid ${color.line}`,
            fontSize: portrait ? 36 : 42,
            fontWeight: 600,
            maxWidth: width * 0.92,
            textAlign: 'center',
          }}
        >
          github.com/ampliflare/mental-menubar
        </div>
        <div style={{ ...by, fontSize: 32, color: color.muted }}>
          Made by Ampliflare
        </div>
      </AbsoluteFill>
      <div
        style={{
          position: 'absolute',
          bottom: 0,
          left: 0,
          height: 10,
          width: `${interpolate(frame, [0, 40], [0, 100], clamp)}%`,
          background: color.accent,
        }}
      />
    </Ground>
  )
}
