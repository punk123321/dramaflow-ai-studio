import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/transformative_plan.dart';

/// A single effect/filter/transition/audio item ported from Concat's
/// `concat-effects/packages` catalogue (154 built-in items).
@immutable
class ConcatEffectItem {
  const ConcatEffectItem({
    required this.id,
    required this.name,
    required this.category,
    required this.kind,
    this.description = '',
  });

  final String id;
  final String name;
  final String category;
  final String kind; // 'effect' | 'filter' | 'transition' | 'audio'
  final String description;
}

/// Full Concat catalogue (154 items) organized cleanly for DramaFlow's editor.
abstract final class ConcatEffectsCatalogue {
  static const List<ConcatEffectItem> effects = [
    ConcatEffectItem(id: 'concat.beat-pulse', name: 'Beat Pulse', category: 'Flash', kind: 'effect', description: 'The picture brightens on every beat of a tempo and falls back between them. Put the clip where the first beat lands.'),
    ConcatEffectItem(id: 'concat.beat-shake', name: 'Beat Shake', category: 'Shake', kind: 'effect', description: 'A hit on every beat at the tempo you set, each knocked a different way, from the moment the clip or layer starts.'),
    ConcatEffectItem(id: 'concat.bloom-pulse', name: 'Bloom Pulse', category: 'Light', kind: 'effect', description: 'A soft bloom over the highlights that breathes in and out.'),
    ConcatEffectItem(id: 'concat.blur-frame', name: 'Blur Frame', category: 'Blur', kind: 'effect', description: 'The picture shrunk in the middle of the frame over a blurred, enlarged copy of itself, with a soft shadow round its edge.'),
    ConcatEffectItem(id: 'concat.chroma-key', name: 'Chroma Key', category: 'Cutout', kind: 'effect', description: 'Keys out a green or blue screen - found by itself, or the colour picked off the picture - even where it is unevenly lit, cleaning its colour off the edges and the spill off the subject. For a black background, use Remove Black.'),
    ConcatEffectItem(id: 'concat.chromatic-aberration', name: 'Chromatic Aberration', category: 'Distort', kind: 'effect', description: 'Red and blue pulled apart towards the edges, the colour fringing of a cheap lens.'),
    ConcatEffectItem(id: 'concat.color-wheels', name: 'Color Wheels', category: 'Color', kind: 'effect', description: 'Lift, gamma and gain: the shadows, midtones and highlights each pushed towards a hue and made brighter or darker.'),
    ConcatEffectItem(id: 'concat.contrast', name: 'Contrast', category: 'Color', kind: 'effect', description: 'More or less contrast in stops about middle grey, highlights past white kept and black never crushed.'),
    ConcatEffectItem(id: 'concat.corona', name: 'Corona', category: 'Film', kind: 'effect', description: 'A cool blue-white corona gathered off the picture\'s blown highlights by a golden-angle spiral blur - built from nothing, not a port of the stock halation.'),
    ConcatEffectItem(id: 'concat.curves', name: 'Curves', category: 'Color', kind: 'effect', description: 'The picture\'s levels bent along curves you draw: luma for brightness alone, then red, green and blue.'),
    ConcatEffectItem(id: 'concat.duotone', name: 'Duotone', category: 'Stylize', kind: 'effect', description: 'The picture printed in two colours: one for the shadows and one for the highlights, blended through the tones between.'),
    ConcatEffectItem(id: 'concat.exposure', name: 'Exposure', category: 'Color', kind: 'effect', description: 'Brighter or darker by stops of light, as the lens would make it, highlights kept.'),
    ConcatEffectItem(id: 'concat.film-grain', name: 'Film Grain', category: 'Stylize', kind: 'effect', description: 'Dancing grain, the texture of film stock.'),
    ConcatEffectItem(id: 'concat.fisheye', name: 'Fisheye', category: 'Distort', kind: 'effect', description: 'The bulge of a very wide lens.'),
    ConcatEffectItem(id: 'concat.flash', name: 'Flash', category: 'Flash', kind: 'effect', description: 'One burst of light when the clip or layer starts, fading back to the picture. Drop it on the beat.'),
    ConcatEffectItem(id: 'concat.flicker', name: 'Flicker', category: 'Flash', kind: 'effect', description: 'The light stutters and dips at random, like a failing bulb or an old projector.'),
    ConcatEffectItem(id: 'concat.gaussian-blur', name: 'Gaussian Blur', category: 'Blur', kind: 'effect', description: 'A soft, even blur.'),
    ConcatEffectItem(id: 'concat.glitch', name: 'Glitch', category: 'Glitch', kind: 'effect', description: 'A broken signal: blocks of the picture jump sideways, lines tear, colours slip apart and scan lines show.'),
    ConcatEffectItem(id: 'concat.glow', name: 'Glow', category: 'Stylize', kind: 'effect', description: 'A soft bloom around the bright parts of the picture.'),
    ConcatEffectItem(id: 'concat.halation', name: 'Halation', category: 'Film', kind: 'effect', description: 'The red-orange halo film lays around its blown highlights, where light passes through the emulsion, scatters off the backing and comes back.'),
    ConcatEffectItem(id: 'concat.halftone', name: 'Halftone', category: 'Retro', kind: 'effect', description: 'The picture reduced to a grid of black and white dots.'),
    ConcatEffectItem(id: 'concat.impact', name: 'Impact', category: 'Shake', kind: 'effect', description: 'One hard hit when the clip or layer starts: the frame jolts, punches in and rings out. Drop it on the beat.'),
    ConcatEffectItem(id: 'concat.kaleidoscope', name: 'Kaleidoscope', category: 'Split & Mirror', kind: 'effect', description: 'The picture reflected round the centre into a ring of mirrored slices that can turn slowly.'),
    ConcatEffectItem(id: 'concat.lens-flare', name: 'Lens Flare', category: 'Light', kind: 'effect', description: 'A bright light shining into the lens: a glowing source, a streak across it, a faint ring, and reflections strung through the middle of the frame.'),
    ConcatEffectItem(id: 'concat.light-leak', name: 'Light Leak', category: 'Light', kind: 'effect', description: 'Warm light spilling in at the edges of the frame, drifting and swelling slowly as on film that let the light in.'),
    ConcatEffectItem(id: 'concat.luma-key', name: 'Luma Key', category: 'Cutout', kind: 'effect', description: 'Keys out the dark of the picture - fire, smoke or sparks shot on black - or, inverted, the light.'),
    ConcatEffectItem(id: 'concat.mirror', name: 'Mirror', category: 'Split & Mirror', kind: 'effect', description: 'One half of the picture reflected onto the other, or one quarter into all four corners.'),
    ConcatEffectItem(id: 'concat.motion-blur', name: 'Motion Blur', category: 'Blur', kind: 'effect', description: 'A streak along a line, as if the camera panned.'),
    ConcatEffectItem(id: 'concat.old-film', name: 'Old Film', category: 'Film', kind: 'effect', description: 'Film run through an old projector: faded warm colour, grain, dark corners, a frame that weaves and flickers, scratches and dust.'),
    ConcatEffectItem(id: 'concat.pixelate', name: 'Pixelate', category: 'Distort', kind: 'effect', description: 'Big square pixels.'),
    ConcatEffectItem(id: 'concat.posterize', name: 'Posterize', category: 'Stylize', kind: 'effect', description: 'Flat bands of colour, like a screen print.'),
    ConcatEffectItem(id: 'concat.prism-shake', name: 'Prism Shake', category: 'Shake', kind: 'effect', description: 'Red, green and blue each shake on their own, so every edge fringes with colour as the frame trembles.'),
    ConcatEffectItem(id: 'concat.remove-black', name: 'Remove Black', category: 'Cutout', kind: 'effect', description: 'Takes out a black background - fire, sparks, smoke, light leaks or a logo shot on black - keeping its glow as see-through light, with no dark fringe, over whatever is beneath and in an export with transparency.'),
    ConcatEffectItem(id: 'concat.rgb-flash', name: 'RGB Flash', category: 'Flash', kind: 'effect', description: 'Red, green and blue jump apart in a bright hit and snap back, again and again.'),
    ConcatEffectItem(id: 'concat.saturation', name: 'Saturation', category: 'Color', kind: 'effect', description: 'Richer or greyer colour, about each pixel\'s own brightness.'),
    ConcatEffectItem(id: 'concat.shake', name: 'Shake', category: 'Shake', kind: 'effect', description: 'A camera that will not keep still: a handheld drift, a nervous jitter or a quake, with a turn and a smear of its own.'),
    ConcatEffectItem(id: 'concat.sharpen', name: 'Sharpen', category: 'Basic', kind: 'effect', description: 'Crisper edges.'),
    ConcatEffectItem(id: 'concat.split-screen', name: 'Split Screen', category: 'Split & Mirror', kind: 'effect', description: 'The picture repeated in tiles: two side by side or stacked, three, four or nine, with a gap between them.'),
    ConcatEffectItem(id: 'concat.strobe', name: 'Strobe', category: 'Flash', kind: 'effect', description: 'Flashes of light over and over at a steady speed, like a club light.'),
    ConcatEffectItem(id: 'concat.vhs-tracking', name: 'VHS Tracking', category: 'Retro', kind: 'effect', description: 'A worn tape playing back: the picture wobbles, a band of torn lines rolls down the frame, colours smear and the bottom edge frays.'),
    ConcatEffectItem(id: 'concat.vignette', name: 'Vignette', category: 'Stylize', kind: 'effect', description: 'Darkened corners that draw the eye to the middle.'),
    ConcatEffectItem(id: 'concat.white-balance', name: 'White Balance', category: 'Color', kind: 'effect', description: 'The picture as if lit warmer or cooler, and turned towards magenta or green, as the eye adapts to the light.'),
    ConcatEffectItem(id: 'concat.zoom-blur', name: 'Zoom Blur', category: 'Blur', kind: 'effect', description: 'A rush towards a point, as if the lens zoomed during the shot.'),
    ConcatEffectItem(id: 'concat.zoom-pulse', name: 'Zoom Pulse', category: 'Shake', kind: 'effect', description: 'The picture punches in on every beat of a tempo and eases back out, streaked by the speed of the zoom.')
  ];

  static const List<ConcatEffectItem> transitions = [
    ConcatEffectItem(id: 'concat.blinds', name: 'Blinds', category: 'Wipe', kind: 'transition', description: 'The frame turns over in strips like window blinds, one after another, the next shot on their backs.'),
    ConcatEffectItem(id: 'concat.blur-dissolve', name: 'Blur Dissolve', category: 'Dissolve', kind: 'transition', description: 'Both shots go soft towards the cut and the swap happens inside the blur, then the next one comes back into focus.'),
    ConcatEffectItem(id: 'concat.clock-wipe', name: 'Clock Wipe', category: 'Wipe', kind: 'transition', description: 'A hand sweeps once round the face of the frame from twelve, leaving the next shot behind it.'),
    ConcatEffectItem(id: 'concat.cube', name: 'Cube', category: 'Spin', kind: 'transition', description: 'The two shots are neighbouring faces of a box that turns a quarter of the way round, with the turning-away face falling into shade.'),
    ConcatEffectItem(id: 'concat.dissolve', name: 'Dissolve', category: 'Basic', kind: 'transition', description: 'One shot melts evenly into the next.'),
    ConcatEffectItem(id: 'concat.doors', name: 'Doors', category: 'Slide', kind: 'transition', description: 'The last shot splits down the middle and both halves slide away, opening onto the next one - or the next shot closes in from both sides.'),
    ConcatEffectItem(id: 'concat.fade-black', name: 'Fade to Black', category: 'Basic', kind: 'transition', description: 'The outgoing shot fades down to black, then the incoming one fades up out of it.'),
    ConcatEffectItem(id: 'concat.fade-white', name: 'Fade to White', category: 'Basic', kind: 'transition', description: 'The outgoing shot fades up to white, then the incoming one fades down out of it.'),
    ConcatEffectItem(id: 'concat.film-burn', name: 'Film Burn', category: 'Dissolve', kind: 'transition', description: 'A warm over-exposed flash burns through the cut.'),
    ConcatEffectItem(id: 'concat.flash-transition', name: 'Flash', category: 'Light', kind: 'transition', description: 'A quick burst of light hides the cut: the last shot blows out and the next one comes out of the glare.'),
    ConcatEffectItem(id: 'concat.glitch-transition', name: 'Glitch', category: 'Glitch', kind: 'transition', description: 'The picture breaks into torn bands that jump sideways and flicker between the two shots until the next one holds.'),
    ConcatEffectItem(id: 'concat.glitch-warp', name: 'Glitch Warp', category: 'Glitch', kind: 'transition', description: 'Chromatic slice tear and digital pixel displacement transition.'),
    ConcatEffectItem(id: 'concat.iris', name: 'Iris', category: 'Wipe', kind: 'transition', description: 'A round opening grows from the centre until the next shot fills the frame.'),
    ConcatEffectItem(id: 'concat.light-leak-flash', name: 'Light Leak Flash', category: 'Light', kind: 'transition', description: 'Organic overexposed film burn flash bridging the cut.'),
    ConcatEffectItem(id: 'concat.light-leak-transition', name: 'Light Leak', category: 'Light', kind: 'transition', description: 'A wash of warm light flares across the frame and the next shot is left behind it as it passes.'),
    ConcatEffectItem(id: 'concat.linear-wipe', name: 'Linear Wipe', category: 'Wipe', kind: 'transition', description: 'A straight line crosses the frame and leaves the next shot behind it.'),
    ConcatEffectItem(id: 'concat.luma-wipe', name: 'Luma Wipe', category: 'Wipe', kind: 'transition', description: 'The next shot shows through the last one\'s brightest parts first and spreads into the shadows, or the other way round.'),
    ConcatEffectItem(id: 'concat.mosaic', name: 'Mosaic', category: 'Dissolve', kind: 'transition', description: 'The last shot breaks into growing squares that turn over one by one to the next, then sharpen back into a picture.'),
    ConcatEffectItem(id: 'concat.push', name: 'Push', category: 'Slide', kind: 'transition', description: 'The next shot shoves the last one out of frame, both moving as one, with a streak of motion blur at full speed.'),
    ConcatEffectItem(id: 'concat.rgb-split-wipe', name: 'RGB Split', category: 'Glitch', kind: 'transition', description: 'Red, green and blue tear apart through the cut, each switching shots at its own moment, and lock back together.'),
    ConcatEffectItem(id: 'concat.ripple', name: 'Ripple', category: 'Distort', kind: 'transition', description: 'Rings run out from the middle as if a stone hit water, and the next shot spreads out behind them.'),
    ConcatEffectItem(id: 'concat.shape-wipe', name: 'Shape Wipe', category: 'Wipe', kind: 'transition', description: 'The next shot shows through a circle, heart or star that grows from the centre until it covers the frame.'),
    ConcatEffectItem(id: 'concat.slide', name: 'Slide', category: 'Slide', kind: 'transition', description: 'The next shot glides in over the last one and settles, casting a soft shadow on the shot it covers.'),
    ConcatEffectItem(id: 'concat.spin', name: 'Spin', category: 'Spin', kind: 'transition', description: 'The frame whirls round, blurring as it turns, and the next shot spins out of the turn and comes to rest.'),
    ConcatEffectItem(id: 'concat.swirl', name: 'Swirl', category: 'Spin', kind: 'transition', description: 'Both shots twist round the centre like water down a drain, and the next one untwists out of the whirl.'),
    ConcatEffectItem(id: 'concat.whip-pan', name: 'Whip Pan', category: 'Wipe', kind: 'transition', description: 'The camera whips sideways so fast the frame smears, and lands on the next shot.'),
    ConcatEffectItem(id: 'concat.zoom-blur-transition', name: 'Zoom Blur', category: 'Zoom', kind: 'transition', description: 'The camera lunges into the last shot in a rush of streaks, and the next one rushes back out to meet it.'),
    ConcatEffectItem(id: 'concat.zoom-transition', name: 'Zoom', category: 'Zoom', kind: 'transition', description: 'One unbroken push of the camera: into the last shot and on out of it into the next, streaked by the speed.')
  ];

  static const List<ConcatEffectItem> filters = [
    ConcatEffectItem(id: 'concat.adjust', name: 'Adjust', category: 'Adjust', kind: 'filter', description: 'The manual colour panel every picture clip carries: exposure, tone, balance, sharpness and edge.'),
    ConcatEffectItem(id: 'concat.after-hours', name: 'After Hours', category: 'Cinematic', kind: 'filter', description: 'Deep blacks, a cool cast over everything but the lamps, colour low, a little grain. Late-night desk and monologue footage.'),
    ConcatEffectItem(id: 'concat.aquamarine', name: 'Aquamarine', category: 'Everyday', kind: 'filter', description: 'Water and sky turned aquamarine and brightened, sand and skin left warm and clean. The beach-day look creators reach for first.'),
    ConcatEffectItem(id: 'concat.autumn', name: 'Autumn', category: 'Scenery', kind: 'filter', description: 'Greens pulled toward amber, the picture dipped in fall light.'),
    ConcatEffectItem(id: 'concat.bleach-bypass', name: 'Bleach Bypass', category: 'Cinematic', kind: 'filter', description: 'The silver-retention film process: colour washed out, contrast pushed hard.'),
    ConcatEffectItem(id: 'concat.blush', name: 'Blush', category: 'Portrait', kind: 'filter', description: 'Skin warmed toward peach and softened, shadows lifted so lines ease, contrast low. Portraits and talking heads; it is meant to run at half strength.'),
    ConcatEffectItem(id: 'concat.bronze', name: 'Bronze', category: 'Retro', kind: 'filter', description: 'Sepia that keeps its contrast and its highlights, so it reads as old film rather than a brown wash.'),
    ConcatEffectItem(id: 'concat.city-lights', name: 'City Lights', category: 'Stylised', kind: 'filter', description: 'Night city: the lights and signs made vivid and blooming, blacks kept deep and cool, faces left clean. Made for the strip.'),
    ConcatEffectItem(id: 'concat.classic-chrome', name: 'Classic Chrome', category: 'Film', kind: 'filter', description: 'Muted highlights and deep, open shadows: the restrained look of a classic colour negative.'),
    ConcatEffectItem(id: 'concat.clean', name: 'Clean', category: 'Everyday', kind: 'filter', description: 'Barely there: neutral, a gentle curve, a touch more colour, and the reds calmed so a face reads even. What a talking head wants.'),
    ConcatEffectItem(id: 'concat.cloudless-sky', name: 'Cloudless Sky', category: 'Everyday', kind: 'filter', description: 'Skies deeper and bluer, foliage cooler and calmer, the rest of the picture and every face untouched. Travel footage.'),
    ConcatEffectItem(id: 'concat.contrast-pop', name: 'Contrast Pop', category: 'Color', kind: 'filter', description: 'Deeper shadows, brighter highlights.'),
    ConcatEffectItem(id: 'concat.cool', name: 'Cool', category: 'Color', kind: 'filter', description: 'Shifts the picture towards daylight shade.'),
    ConcatEffectItem(id: 'concat.cool-blue', name: 'Cool Blue', category: 'Cinematic', kind: 'filter', description: 'Blue in the shadows and midtones, highlights and skin left neutral, contrast up. Cities at dusk.'),
    ConcatEffectItem(id: 'concat.cyberpunk', name: 'Cyberpunk', category: 'Cinematic', kind: 'filter', description: 'Magenta into the shadows, cyan into the light, pushed hard and neon-bright.'),
    ConcatEffectItem(id: 'concat.delicious', name: 'Delicious', category: 'Food', kind: 'filter', description: 'Warm and saturated, the appetising push every food shot wants.'),
    ConcatEffectItem(id: 'concat.dreamy', name: 'Dreamy', category: 'Vibe', kind: 'filter', description: 'A soft, hazy bloom over lifted pastel blacks.'),
    ConcatEffectItem(id: 'concat.falling-dust', name: 'Falling Dust', category: 'Retro', kind: 'filter', description: 'A warm fade with dust drifting down through it and a light leak in one corner. The CPU shows the fade and a whisper of noise.'),
    ConcatEffectItem(id: 'concat.film', name: 'Film', category: 'Cinematic', kind: 'filter', description: 'A film curve with a real toe and shoulder, warm halation around the lights, and grain that moves. Print stock, not a filter.'),
    ConcatEffectItem(id: 'concat.fresh', name: 'Fresh', category: 'Everyday', kind: 'filter', description: 'Daylight footage made to pop: midtones lifted, colour brought up where it is muted, a breath of mint in the brightest whites, skin left alone.'),
    ConcatEffectItem(id: 'concat.golden-hour', name: 'Golden Hour', category: 'Everyday', kind: 'filter', description: 'Late light: a warm balance that keeps its brightness, orange in the highlights, a whisper of magenta in the shadows, blacks lifted a touch.'),
    ConcatEffectItem(id: 'concat.high-contrast-mono', name: 'High-Contrast Mono', category: 'Black & White', kind: 'filter', description: 'Black and white pushed hard: deep blacks, bright whites, nothing in between.'),
    ConcatEffectItem(id: 'concat.indie', name: 'Indie', category: 'Cinematic', kind: 'filter', description: 'Muted and green-teal through the midtones, a gentle film curve, warmth only where a face is. The quiet grade of an indie film.'),
    ConcatEffectItem(id: 'concat.instant-print', name: 'Instant Print', category: 'Retro', kind: 'filter', description: 'The instant print: a cream matte, warm highlights, cyan creeping into the shadows, a little softness in the corners.'),
    ConcatEffectItem(id: 'concat.landscape-pop', name: 'Vivid Landscape', category: 'Scenery', kind: 'filter', description: 'Greens and blues pushed richer, the punch a travel shot wants.'),
    ConcatEffectItem(id: 'concat.linen', name: 'Linen', category: 'Everyday', kind: 'filter', description: 'Whitewash\'s warm twin: the same soft matte with cream in the whites and a little gold in the middle. Interiors and morning light.'),
    ConcatEffectItem(id: 'concat.luminous', name: 'Luminous', category: 'Portrait', kind: 'filter', description: 'Faces brightened and evened: skin lifted, reds calmed, the balance neutral, the rest of the frame left where it was.'),
    ConcatEffectItem(id: 'concat.mint-haze', name: 'Mint Haze', category: 'Stylised', kind: 'filter', description: 'Soft green through the midtones and whites, colour muted, a light matte. The trend look, gentle enough for a face.'),
    ConcatEffectItem(id: 'concat.mono', name: 'Mono', category: 'Retro', kind: 'filter', description: 'Black and white through a coloured filter: red darkens skies and lightens skin, green does the reverse. A little grain if you want it.'),
    ConcatEffectItem(id: 'concat.moody', name: 'Moody', category: 'Cinematic', kind: 'filter', description: 'Blacks crushed by a film toe, colour drained, bronze through the middle, cool in the shadows, the corners closing in.'),
    ConcatEffectItem(id: 'concat.natural', name: 'Natural', category: 'Portrait', kind: 'filter', description: 'A gentle, true-to-life lift: barely-there warmth, skin left alone.'),
    ConcatEffectItem(id: 'concat.neon', name: 'Neon', category: 'Stylised', kind: 'filter', description: 'Magenta in the shadows, cyan in the highlights, hard contrast, colour turned up, and the lights themselves blooming. Night streets and signage.'),
    ConcatEffectItem(id: 'concat.night', name: 'Night', category: 'Cinematic', kind: 'filter', description: 'Low light opened up: shadows lifted with the noise softened before it rises, whites held, the blue of the night kept.'),
    ConcatEffectItem(id: 'concat.noir', name: 'Noir', category: 'Cinematic', kind: 'filter', description: 'Desaturated and heavy, with a cold cast into the shadows and the corners dimmed.'),
    ConcatEffectItem(id: 'concat.pink-fuzz', name: 'Pink Fuzz', category: 'Stylised', kind: 'filter', description: 'Low contrast, pink and lavender in the light, and a soft bloom over it all. The dreamy one.'),
    ConcatEffectItem(id: 'concat.point-and-shoot', name: 'Point and Shoot', category: 'Retro', kind: 'filter', description: 'The 2000s point-and-shoot: hard flash, whites blown, colour up, a cool cyan cast, over-sharpened with the sensor\'s noise.'),
    ConcatEffectItem(id: 'concat.retro-70s', name: 'Retro 70s', category: 'Film', kind: 'filter', description: 'A heavy warm fade with a yellowed, sun-bleached cast.'),
    ConcatEffectItem(id: 'concat.retro-cartoon', name: 'Retro Cartoon', category: 'Stylised', kind: 'filter', description: 'Flat bands of colour with inked edges, like a printed comic.'),
    ConcatEffectItem(id: 'concat.rosy', name: 'Rosy', category: 'Portrait', kind: 'filter', description: 'A soft pink lift into the highlights, flattering and warm.'),
    ConcatEffectItem(id: 'concat.sci-fi', name: 'Sci-Fi', category: 'Cinematic', kind: 'filter', description: 'A cool, sterile steel-and-teal grade, saturation held back.'),
    ConcatEffectItem(id: 'concat.silver', name: 'Silver', category: 'Black & White', kind: 'filter', description: 'A cool, soft black and white with the shadows lifted, like a silver print.'),
    ConcatEffectItem(id: 'concat.soft-light', name: 'Soft Light', category: 'Everyday', kind: 'filter', description: 'A matte: blacks lifted, whites eased down, contrast low, and a soft bloom in the light with cream in it. Airy and flattering.'),
    ConcatEffectItem(id: 'concat.spooky', name: 'Spooky', category: 'Stylised', kind: 'filter', description: 'Drained colour, a green-cyan cast, a hard toe, and a heavy vignette. For the season.'),
    ConcatEffectItem(id: 'concat.super-8', name: 'Super 8', category: 'Film', kind: 'filter', description: 'Faded, warm and grainy: an old home movie run through a projector.'),
    ConcatEffectItem(id: 'concat.teal-orange', name: 'Teal & Orange', category: 'Cinematic', kind: 'filter', description: 'Teal in the shadows, orange in the highlights, skin held as skin, a film curve over it. The blockbuster grade, and the most requested look there is.'),
    ConcatEffectItem(id: 'concat.tropical', name: 'Tropical', category: 'Scenery', kind: 'filter', description: 'Saturated and bright, the water pushed teal.'),
    ConcatEffectItem(id: 'concat.vaporwave', name: 'Vaporwave', category: 'Vibe', kind: 'filter', description: 'Magenta and cyan pushed hard, a saturated retro-synth cast.'),
    ConcatEffectItem(id: 'concat.vhs', name: 'VHS', category: 'Retro', kind: 'filter', description: 'Colour bleeding sideways, scan lines, softness, tape noise and too much saturation, with the slight vertical smear of a worn head.'),
    ConcatEffectItem(id: 'concat.vibrance', name: 'Vibrance', category: 'Color', kind: 'filter', description: 'Richer colour where it is muted, without blowing out what is already strong.'),
    ConcatEffectItem(id: 'concat.vintage', name: 'Vintage', category: 'Retro', kind: 'filter', description: 'A seventies print: matte blacks and whites, colour faded, greens gone to yellow, a soft vignette.'),
    ConcatEffectItem(id: 'concat.vivid', name: 'Vivid', category: 'Everyday', kind: 'filter', description: 'Colour that sings and contrast that bites, with a little edge: the look that reads as a better camera. Skin is held back from the boost.'),
    ConcatEffectItem(id: 'concat.walnut', name: 'Walnut', category: 'Everyday', kind: 'filter', description: 'The café look: warm brown through the middle, greens muted to olive, contrast eased. Cosy, and kind to wood and skin alike.'),
    ConcatEffectItem(id: 'concat.warm', name: 'Warm', category: 'Color', kind: 'filter', description: 'Shifts the picture towards candlelight.'),
    ConcatEffectItem(id: 'concat.wet-street', name: 'Wet Street', category: 'Cinematic', kind: 'filter', description: 'Cool, hazy and drained, with the wet reflections lifted and blooming. Street-level walks at the end of the day.'),
    ConcatEffectItem(id: 'concat.whitewash', name: 'Whitewash', category: 'Everyday', kind: 'filter', description: 'Bright and matte: whites soft and cool, blacks lifted well off the floor, colour quiet. The clean minimal look of a white room.'),
    ConcatEffectItem(id: 'concat.window-seat', name: 'Window Seat', category: 'Cinematic', kind: 'filter', description: 'Soft cinema: blacks lifted, the light blooming warm, shadows a touch cool, skin kept. The look of a story told in a window seat.'),
    ConcatEffectItem(id: 'concat.winter-cool', name: 'Winter Cool', category: 'Scenery', kind: 'filter', description: 'Desaturated and blue, the blacks lifted to a matte wintry haze.')
  ];

  static const List<ConcatEffectItem> audio = [
    ConcatEffectItem(id: 'concat.bass', name: 'Bass', category: 'Tone', kind: 'audio', description: 'More low end.'),
    ConcatEffectItem(id: 'concat.bright', name: 'Bright', category: 'Tone', kind: 'audio', description: 'Air and presence: a lift above six kilohertz.'),
    ConcatEffectItem(id: 'concat.cathedral', name: 'Cathedral', category: 'Space', kind: 'audio', description: 'Stone and height: reflections that take a while to arrive.'),
    ConcatEffectItem(id: 'concat.chipmunk', name: 'Chipmunk', category: 'Voice', kind: 'audio', description: 'Higher and squeakier.'),
    ConcatEffectItem(id: 'concat.deep', name: 'Deep', category: 'Voice', kind: 'audio', description: 'Lower and fuller.'),
    ConcatEffectItem(id: 'concat.denoise', name: 'Noise Reduction', category: 'Clean', kind: 'audio', description: 'Takes the hum and hiss out from under the voice.'),
    ConcatEffectItem(id: 'concat.distorted', name: 'Distorted', category: 'Tone', kind: 'audio', description: 'Driven hard and clipped.'),
    ConcatEffectItem(id: 'concat.echo', name: 'Echo', category: 'Space', kind: 'audio', description: 'One repeat, fading.'),
    ConcatEffectItem(id: 'concat.enhance-voice', name: 'Enhance Voice', category: 'Clean', kind: 'audio', description: 'Clears the room out of a recording: rumble, hiss, sibilance and uneven level.'),
    ConcatEffectItem(id: 'concat.hall', name: 'Hall', category: 'Space', kind: 'audio', description: 'A concert hall: long, even reflections.'),
    ConcatEffectItem(id: 'concat.lofi', name: 'Lo-fi', category: 'Tone', kind: 'audio', description: 'A small old speaker: no top end, and a grain to the sound.'),
    ConcatEffectItem(id: 'concat.loudness', name: 'Normalize Loudness', category: 'Clean', kind: 'audio', description: 'Brings the whole clip to one loudness, the way broadcast and the platforms expect.'),
    ConcatEffectItem(id: 'concat.megaphone', name: 'Megaphone', category: 'Voice', kind: 'audio', description: 'Harsh, mid-focused projection from a handheld megaphone.'),
    ConcatEffectItem(id: 'concat.pitch', name: 'Pitch', category: 'Voice', kind: 'audio', description: 'Up or down by semitones, the length untouched.'),
    ConcatEffectItem(id: 'concat.plate', name: 'Plate', category: 'Space', kind: 'audio', description: 'A studio plate: dense, bright and short.'),
    ConcatEffectItem(id: 'concat.radio', name: 'Radio', category: 'Tone', kind: 'audio', description: 'A small speaker on a long wave: narrow band, a little crunch.'),
    ConcatEffectItem(id: 'concat.robot', name: 'Robot', category: 'Voice', kind: 'audio', description: 'A metallic, modulated voice.'),
    ConcatEffectItem(id: 'concat.room', name: 'Room', category: 'Space', kind: 'audio', description: 'The early reflections of a room.'),
    ConcatEffectItem(id: 'concat.stadium', name: 'Stadium', category: 'Space', kind: 'audio', description: 'Vast stadium echoes and reverberations across a massive arena.'),
    ConcatEffectItem(id: 'concat.sweet', name: 'Sweet', category: 'Voice', kind: 'audio', description: 'A brighter, lighter, closer voice. Pitch at 0 follows the amount.'),
    ConcatEffectItem(id: 'concat.telephone', name: 'Telephone', category: 'Tone', kind: 'audio', description: 'The narrow band of a phone line.'),
    ConcatEffectItem(id: 'concat.treble', name: 'Treble', category: 'Tone', kind: 'audio', description: 'More sparkle.'),
    ConcatEffectItem(id: 'concat.underwater', name: 'Underwater', category: 'Space', kind: 'audio', description: 'Submerged beneath the surface with heavy low-pass filtering.'),
    ConcatEffectItem(id: 'concat.vinyl', name: 'Vinyl', category: 'Tone', kind: 'audio', description: 'Warm, vintage turntable character with band-limited sound.'),
    ConcatEffectItem(id: 'concat.whisper', name: 'Whisper', category: 'Voice', kind: 'audio', description: 'Airy, breathy tone with attenuated low end and enhanced presence.')
  ];

  static List<ConcatEffectItem> byTab(String tab) => switch (tab) {
        'Effects' => effects,
        'Transitions' => transitions,
        'Filters' => filters,
        'Audio FX' => audio,
        _ => [...effects, ...filters, ...transitions, ...audio],
      };
}

/// Concat-style Effects / Filters / Transitions Drawer:
/// - Inline horizontal card strip with `🔍 All` button
/// - Center-Zero (-100%..0..+100%) Intensity Slider
/// - Tapping `🔍 All` opens the full Concat-style Modal Sheet (`Browse` | `Adjust`
///   tabs, `Search effects` box, Category Pills, and 3-Column Grid).
class TeConcatEffectsBar extends StatefulWidget {
  const TeConcatEffectsBar({
    super.key,
    required this.selectedOp,
    required this.onApplyPreset,
    required this.onIntensityChanged,
    this.initialTab = 'All',
  });

  final TransformOp? selectedOp;
  final void Function(String presetId, Map<String, Object?> patch) onApplyPreset;
  final void Function(TransformOp op, double intensityPct, bool save) onIntensityChanged;
  final String initialTab;

  @override
  State<TeConcatEffectsBar> createState() => _TeConcatEffectsBarState();
}

class _TeConcatEffectsBarState extends State<TeConcatEffectsBar> {
  static const _tabs = ['All', 'Effects', 'Transitions', 'Filters', 'Audio FX'];
  late String _selectedTab = _tabs.contains(widget.initialTab) ? widget.initialTab : 'All';
  String _activeId = '';
  String _activeName = '';
  double _intensityPct = 50.0;

  @override
  void initState() {
    super.initState();
    _syncFromOp();
  }

  @override
  void didUpdateWidget(covariant TeConcatEffectsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab && _tabs.contains(widget.initialTab)) {
      _selectedTab = widget.initialTab;
    }
    // A different clip was selected: show ITS effect and strength, not the last pick of the previous one.
    if (oldWidget.selectedOp?.id != widget.selectedOp?.id) _syncFromOp();
  }

  /// Shows what the selected clip already has (`concatId`, `intensity`); nothing is ticked when it has none.
  void _syncFromOp() {
    final p = widget.selectedOp?.params;
    final id = p?['concatId'];
    final pct = p?['intensity'];
    ConcatEffectItem? found;
    if (id is String) {
      for (final it in ConcatEffectsCatalogue.byTab('All')) {
        if (it.id == id) {
          found = it;
          break;
        }
      }
    }
    _activeId = found?.id ?? '';
    _activeName = found?.name ?? '';
    if (pct is num) _intensityPct = pct.toDouble().clamp(-100.0, 100.0);
  }

  Map<String, Object?> _buildPatch(String id, String kind, double pct) {
    final mag = (pct.abs() / 100.0).clamp(0.0, 1.0);
    final signed = pct / 100.0;
    final currentKind = widget.selectedOp?.params['kind'] as String?;

    if (kind == 'audio') {
      return {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'gain': double.parse((1.0 + signed * 0.8).toStringAsFixed(2)),
      };
    }

    if (id.contains('mirror')) {
      return {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'horizontal': true,
        'vertical': pct < 0,
      };
    }

    if (id.contains('blur') || id == 'concat.pixelate') {
      final blurStrength = double.parse((5.0 + mag * 45.0).clamp(5.0, 60.0).toStringAsFixed(1));
      return {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'strength': blurStrength,
        if (currentKind == 'blurBox') 'edge': true,
      };
    }

    if (id.contains('zoom')) {
      final zoomVal = double.parse((1.0 + mag * 1.8).clamp(1.0, 3.0).toStringAsFixed(2));
      return {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'zoom': zoomVal,
        'cx': 0.5,
        'cy': 0.5,
      };
    }

    final validSize = double.parse((0.04 + mag * 0.45).clamp(0.03, 0.95).toStringAsFixed(3));
    return {
      'concatId': id,
      'concatKind': kind,
      'intensity': pct.round(),
      'size': validSize,
      if (currentKind == 'tint' || kind == 'filter') 'kind': 'tint',
      if (currentKind == 'tint' || kind == 'filter') 'color': 0xFF00E5FF,
    };
  }

  void _pickItem(ConcatEffectItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      _activeId = item.id;
      _activeName = item.name;
    });
    widget.onApplyPreset(item.id, _buildPatch(item.id, item.kind, _intensityPct));
  }

  Future<void> _openAllSheet() async {
    HapticFeedback.selectionClick();
    final picked = await showModalBottomSheet<ConcatEffectItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111315),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ConcatAllEffectsSheet(
        initialTab: _selectedTab,
        activeId: _activeId,
        intensityPct: _intensityPct,
        onIntensityChanged: (v, save) {
          setState(() => _intensityPct = v);
          final op = widget.selectedOp;
          if (op != null) widget.onIntensityChanged(op, v, save);
        },
      ),
    );
    if (picked != null) _pickItem(picked);
  }

  @override
  Widget build(BuildContext context) {
    const lime = Color(0xFFA3E635);
    final items = ConcatEffectsCatalogue.byTab(_selectedTab);
    final op = widget.selectedOp;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111315),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_fix_high_rounded, size: 16, color: lime),
              const SizedBox(width: 6),
              Text(
                '$_selectedTab (${items.length})',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              // Concat-style `🔍 All` button
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _openAllSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_rounded, size: 14, color: lime),
                      SizedBox(width: 4),
                      Text('All', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final t = _tabs[idx];
                final active = _selectedTab == t;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedTab = t);
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: active ? lime.withValues(alpha: 0.2) : Colors.white10,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: active ? lime : Colors.white12),
                    ),
                    child: Text(
                      t,
                      style: TextStyle(
                        color: active ? lime : Colors.white70,
                        fontSize: 11,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = items[idx];
                final active = _activeId == item.id;
                final cardTint = _kindTint(item.kind);
                return GestureDetector(
                  onTap: () => _pickItem(item),
                  child: SizedBox(
                    width: 66,
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: cardTint.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active ? lime : Colors.white12,
                              width: active ? 2 : 1,
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                item.name.characters.take(2).toString().toUpperCase(),
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                              if (active)
                                Positioned(
                                  bottom: 2,
                                  right: 2,
                                  child: Container(
                                    width: 15,
                                    height: 15,
                                    decoration: const BoxDecoration(color: lime, shape: BoxShape.circle),
                                    child: const Icon(Icons.check, size: 10, color: Colors.black),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: active ? Colors.white : DfColors.muted,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                // Only the pick that belongs to the tab on screen (Effects must not show a Filters pick).
                ConcatEffectsCatalogue.byTab(_selectedTab).any((e) => e.id == _activeId) ? _activeName : '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '${_intensityPct.round()}%',
                style: const TextStyle(color: lime, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          _CenterZeroSlider(
            value: _intensityPct,
            min: -100,
            max: 100,
            activeColor: lime,
            onChanged: (v) {
              setState(() => _intensityPct = v);
              if (op != null) widget.onIntensityChanged(op, v, false);
            },
            onChangeEnd: (v) {
              if (op != null) widget.onIntensityChanged(op, v, true);
            },
          ),
        ],
      ),
    );
  }
}

Color _kindTint(String kind) => switch (kind) {
      'transition' => const Color(0xFF0E7490),
      'filter' => const Color(0xFF6D28D9),
      'audio' => const Color(0xFF047857),
      _ => const Color(0xFF9D174D),
    };

/// Full Concat-style Browse / Adjust 3-Column Searchable Effects Sheet.
class _ConcatAllEffectsSheet extends StatefulWidget {
  const _ConcatAllEffectsSheet({
    required this.initialTab,
    required this.activeId,
    required this.intensityPct,
    required this.onIntensityChanged,
  });

  final String initialTab;
  final String activeId;
  final double intensityPct;
  final void Function(double v, bool save) onIntensityChanged;

  @override
  State<_ConcatAllEffectsSheet> createState() => _ConcatAllEffectsSheetState();
}

class _ConcatAllEffectsSheetState extends State<_ConcatAllEffectsSheet> {
  int _mode = 0; // 0 = Browse, 1 = Adjust
  String _query = '';
  String _category = 'All';
  late double _intensity = widget.intensityPct;

  @override
  Widget build(BuildContext context) {
    const lime = Color(0xFFA3E635);
    final baseItems = ConcatEffectsCatalogue.byTab(widget.initialTab);
    final categories = <String>['All', ...{for (final it in baseItems) it.category}.toList()..sort()];
    final q = _query.trim().toLowerCase();
    final filtered = baseItems.where((it) {
      if (_category != 'All' && it.category != _category) return false;
      if (q.isNotEmpty && !it.name.toLowerCase().contains(q) && !it.category.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollCtrl) {
        return Column(
          children: [
            const SizedBox(height: 8),
            // Browse | Adjust Header Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _mode = 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: _mode == 0 ? lime : Colors.transparent, width: 2.2)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Browse',
                          style: TextStyle(color: _mode == 0 ? lime : Colors.white60, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _mode = 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: _mode == 1 ? lime : Colors.transparent, width: 2.2)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Adjust',
                          style: TextStyle(color: _mode == 1 ? lime : Colors.white60, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            if (_mode == 1)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text('Intensity', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text('${_intensity.round()}%', style: const TextStyle(color: lime, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _CenterZeroSlider(
                      value: _intensity,
                      min: -100,
                      max: 100,
                      activeColor: lime,
                      onChanged: (v) {
                        setState(() => _intensity = v);
                        widget.onIntensityChanged(v, false);
                      },
                      onChangeEnd: (v) => widget.onIntensityChanged(v, true),
                    ),
                  ],
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Search effects',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54, size: 20),
                    filled: true,
                    fillColor: const Color(0xFF1A1D24),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final c = categories[i];
                    final on = _category == c;
                    return GestureDetector(
                      onTap: () => setState(() => _category = c),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: on ? lime.withValues(alpha: 0.2) : const Color(0xFF1A1D24),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: on ? lime : Colors.white12),
                        ),
                        child: Text(
                          c,
                          style: TextStyle(color: on ? lime : Colors.white70, fontSize: 11.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: GridView.builder(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.92,
                  ),
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    final active = item.id == widget.activeId;
                    final tint = _kindTint(item.kind);
                    return GestureDetector(
                      onTap: () => Navigator.of(context).pop(item),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? lime : Colors.white12, width: active ? 2 : 1),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              item.name.characters.take(2).toString().toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              item.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white54, fontSize: 9.5),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CenterZeroSlider extends StatelessWidget {
  const _CenterZeroSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.activeColor,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final Color activeColor;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  void _updateFromDx(double dx, double width) {
    if (width <= 0) return;
    final frac = (dx / width).clamp(0.0, 1.0);
    final v = min + frac * (max - min);
    final snapped = v.abs() < 3.0 ? 0.0 : double.parse(v.toStringAsFixed(0));
    onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: LayoutBuilder(builder: (context, bc) {
        final w = bc.maxWidth;
        final span = (max - min) == 0 ? 1.0 : (max - min);
        final zeroFrac = ((0.0 - min) / span).clamp(0.0, 1.0);
        final valFrac = ((value - min) / span).clamp(0.0, 1.0);
        final zeroX = zeroFrac * w;
        final valX = valFrac * w;
        final fillLeft = zeroX < valX ? zeroX : valX;
        final fillWidth = (valX - zeroX).abs();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromDx(d.localPosition.dx, w),
          onTapUp: (_) => onChangeEnd(value), // a plain tap is saved too, not only a drag
          onHorizontalDragUpdate: (d) => _updateFromDx(d.localPosition.dx, w),
          onHorizontalDragEnd: (_) => onChangeEnd(value),
          onHorizontalDragCancel: () => onChangeEnd(value),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 6,
                width: w,
                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
              ),
              Positioned(
                left: fillLeft,
                child: Container(
                  height: 6,
                  width: fillWidth,
                  decoration: BoxDecoration(color: activeColor, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              Positioned(
                left: zeroX - 1.5,
                child: Container(width: 3, height: 14, color: Colors.white70),
              ),
              Positioned(
                left: (valX - 8).clamp(0.0, w - 16.0),
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: activeColor, width: 2),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
