# Launch video

A 30-second silent video of Mental Menubar, in Ampliflare's look, made with
[Remotion](https://www.remotion.dev). It cuts four short pieces out of a
screen recording and frames them between title cards.

## Making it

```sh
cd video
npm install
npm run studio              # preview and scrub
npm run render -- --stills  # one frame of each scene, both sizes
npm run render              # the videos
```

The recording isn't in git. Put it at `public/media/demo.mp4` first. It's the
whole MacBook screen, 3324 by 2160.

Each render writes two files to `out/`:

- `mental-menubar-landscape.mp4`, 1920 by 1080, for the site and posts.
- `mental-menubar-portrait.mp4`, 1080 by 1350, for phone feeds.

## Changing it

- **Scenes, words and timing** are in `src/Launch.tsx`. A shot's `from` is
  the second in the recording where it starts.
- **Cameras.** A shot's `start` and `end` camera is a centre `x` and a width
  `w`, both as fractions of the screen. The camera always starts at the top
  of the screen. It never goes below 80% of the height, so the captions
  burned into the recording's bottom stay out.
- **Look.** `src/theme.ts` has the colours and fonts, taken from the
  Ampliflare homepage. `src/scenes.tsx` has each kind of scene.

Remotion is free for individuals and companies of up to three people.
