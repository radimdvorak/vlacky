# What's new

[Česky](CHANGELOG.md) | **English**

An overview of changes by released version for Android, Windows and Linux. New items go into **Unreleased**; on release they move under the version number. The first paragraph of a version is a short summary the game shows in the update menu (at most 140 characters). The whole version section makes up the GitHub release notes and may be at most 2000 characters.

## [Unreleased]

- The Places menu gained an **Observatory**: a round white tower with a blue-grey dome that you place, move and turn like a house. At night its dome turns very slowly and its little windows glow; in winter the dome and step carry snow. Tap it with the Hand: the dome opens and you look at the sky from the observatory. In the evening and at night figures may wish for it and walk there along the footpaths, from far away by train or bus too. In the evening and at night you can also give them a lift there by car when they wave by the road. They look up for a while or go inside and come out again a little later; you can also put a figure there yourself. While someone is inside, the door window glows warmly with a small figure silhouette. A newly built Village already has one, at a quiet edge away from the street lamps.

## [0.59.0] – 2027-01-01

The whole game can now be played in English, the main menu is clearer and the Back button never ends the game by accident.

- A clearer main menu: a new world has its own button just left of ☰ (a landscape with a house and a green plus) and opens only the five world pictures; Empty meadow has a picture of a meadow instead of arrows. The ☰ menu keeps Appearance (control look), Language and Look and performance; for grown-ups there is a wide row with a padlock, and a short tap on it opens a page with Sound, Updates, Error reports, World sharing and Sky (Sky now needs a longer press too). A new world still asks for confirmation and can be undone.
- The whole game can be played in English: in the ☰ menu, in the Jazyk / Language section, choose Auto (by device, globe), Čeština with the Czech flag or English with the British flag. Menus, in-play notices, 3D controls, the sky and the grown-up panels switch at once, with no restart, and the choice is remembered on the device. Spoken names in the sky are Czech only for now and stay silent in English.
- The Back button on a tablet and the Escape key make at most one step per press: they close an open window or menu, then Cinema, the Planetarium or driving yourself. From 3D, Back then goes to the map and on the map it does nothing, so it never ends the game by accident; you leave with the Home button or gesture, and the game saves as you do. Back does not cancel an update download. A button held down while Escape is pressed will not act when released.
- Undo after a new world brings back the previous world at the first tap. Figures who walk to a playground, garden or home by themselves, and whoever takes a crate of produce, no longer add their own Undo step or clear Redo.
- The new-world question shows a picture of the currently chosen world on its button, menus at the top right open aligned with the ☰ button, and the British flag has clean edges.

## [0.58.3] – 2027-01-01

Bigger woods in finished worlds, calmer 3D walking figures and the first experimental Linux package.

- The finished worlds Village, Town and Waterside have slightly bigger, more continuous woods.
- When many figures are walking in 3D at once, their walking no longer switches needlessly between detailed and simple.
- An experimental package for Linux x86_64 has been added for download on GitHub; unzip it, run `./Vlacky.sh` and update by hand.
- A grown-up can turn on error reports on Linux too (off by default). It works only when launched via `./Vlacky.sh`, which passes no other shell variables to the game. Details are in the privacy policy.

## [0.58.2] – 2026-12-30

Smoother 3D in busy traffic on a tablet and cleaner road joins with Grid.

- 3D is smoother even in a busier world: on a tablet it jolts less when many cars and trains are moving.
- With Grid, roads join cleanly at right angles, also at right angles to an existing road and at a loose end.

## [0.58.1] – 2026-12-30

Smoother 3D in busier tablet worlds and faster, smoother first entry into 3D.

- 3D is smoother on a tablet even in a busier world: the landscape is drawn more lightly, with shading done together instead of in hundreds of pieces, so the picture jolts less. With a bus, open doors no longer stick the change of detail.
- First entry into 3D is faster: the scene is prepared step by step in small pieces under the message "Preparing the 3D landscape…".

## [0.58.0] – 2026-12-29

A new signal with an arm guards trains on the track, and a gold band on the map shows where the switch points.

- The new **Signal** in the Railway menu stops a train when another is just ahead of it. Place it by tapping right beside the track; tap again to flip it.
- The set direction of a switch is now shown on the map by a bold gold band, easy to see even when zoomed out.

## [0.57.0] – 2026-12-29

A new world can start finished: Village, Town or Waterside. And a map full of walking figures runs more smoothly.

- A new world can start ready-made: in the ☰ menu, beside the empty meadow and random landscape, there are now **Village**, **Town** and **Waterside**. Houses, roads, playgrounds, trains and cars are already in place and moving, different every time – and everything can still be rebuilt.
- The Back button on a phone and tablet closes the new-world question instead of ending the game.
- A map with many walking figures runs more smoothly, and the game does not stall when one of them sets off.
- The world saves even when a train stands with its end exactly at the end of the track beyond a switch.

## [0.56.0] – 2026-12-28

Cars get muddy off-road and wash in foam at the fuel station. Trains alternate at switches, shown by gold rails in 3D.

- A car, bus or truck slowly gets muddy from driving freely off-road, and in winter from slushy snow. The mud is saved with the vehicle.
- Stop a dirty vehicle under the roof of a fuel station: foam with bubbles covers it and in a moment it gleams clean. In 3D you can watch the wash straight from the cab.
- In 3D the fuel station has a higher roof, so a bus and truck fit under it too, and the posts no longer stand in cars' way.
- A train driving by itself sets the switch at a fork the opposite way to last time – straight once, branching the next. If you set the switch yourself, your setting applies to the next passage.
- The set direction of a switch can be seen in 3D on the gold rails, from above and from the cab, in all seasons and at night.
- Before a fork, large "Which way shall we go?" arrows appear at the followed train, as with cars. Tapping an arrow sets the switch the way you want to go – also for a train not currently driving by itself.
- When a train reverses wagons-first over a switch, wagons and locomotive always take the same route.

## [0.55.0] – 2026-12-28

Give a lift to a figure who waves at you by the road. A big yellow arrow in 3D shows the way to their destination.

- Give a figure a lift: when you drive a car, someone by the road sometimes waves and shows in a bubble where they would like to go. Stop in the orange circle and they get in. In 3D a big yellow arrow ahead of the car shows the way, and in the green circle at the destination the figure gets out by themselves and goes off to play, home or to a stop.
- You can see who is riding with you in the round picture by the speedometer. Tap it to let them out on the way too, when it is safe nearby.
- When a figure reaches a playground, garden or home by themselves during your drive, the drive no longer ends because of that.

## [0.54.1] – 2026-12-28

Smoother driving in 3D: the picture jolts less when a wish bubble or a braking car first appears.

- Driving in 3D is smoother: the picture no longer jolts so much when a new wish bubble appears or a car brakes for the first time.

## [0.54.0] – 2026-12-28

Drive through piles of leaves, snow and hay, and head across the meadow as far as you like.

- While driving freely you can head across the meadow, far from roads and buildings. No invisible boundary stops you any more.
- With the ▶ button you can send a parked car back to a free road even from far away. Return to the tracks takes you back to the buildings.
- In autumn you sometimes find a pile of golden leaves by a wood, in summer a hay pile by a field and in winter a snowdrift on the meadow. When you drive into it freely, it softly bursts apart with a rustle or a "puff"; the car drives calmly on. The Ambient sounds switch turns the sound off.

## [0.53.0] – 2026-12-27

Draw with a car in snow, on a meadow and in crops, ride through new fields in 3D and choose cars' way at a junction.

- A car, bus or truck you drive leaves tyre tracks in snow and on a meadow. You can draw a heart or a circle with them; they show in 3D and on the map and disappear by themselves after a few minutes.
- Fields in 3D look like fields: green crops in spring, dense golden grain in summer, rows of stubble in autumn and stalks poking through snow in winter.
- When you drive into a field, the crops lie down under the wheels, rustle quietly and stand up again after a while.
- The Sound window gained the Ambient sounds switch, which turns off the rustle of a field. On a narrow phone the Track list heading shows in the window again.
- When you follow a car, bus or truck driving by itself in 3D, large arrows appear before a junction. The arrow where the vehicle means to go gently glows and breathes. Tap to choose where it turns; steering, braking and giving way stay automatic. Without a tap it goes as before. After the junction there is a moment with no arrows, so the next offer is recognisable as new.
- On an empty meadow in 3D, tufts of grass and flowers are no longer missing.
- The 2D map is drawn more smoothly when playing on several playgrounds.
- Pause now also stops figures and animals already walking, getting on, hopping or waving somewhere, and crates sliding down. After resuming they continue from the same place and do not lose their destination.

## [0.52.2] – 2026-12-27

Smooth driving at bridge junctions and a steering wheel that turns with the assistant.

- At road-bridge junctions a car, bus or truck driven by hand no longer sticks on invisible railings, and slides smoothly round the bend on the bridge.
- When the driving assistant steers by itself, the on-screen steering wheel turns with it.

## [0.52.1] – 2026-12-27

Clearer roads in 3D at bridges and ramps, driving sounds you can turn off, nimbler steering and traffic lights on bridges.

- The Sound window gained the Driving sounds switch: it silences the engine and other sounds of the driven vehicle; horns, train whistles and other sounds stay.
- Traffic lights and signs on road bridges and their ramps now stand at road height: they no longer sink in water or vanish in the embankment, and a bracket by the railing holds them on the bridge. By water and at a railway bridge the post moves to a better spot; where there is no spot on the bridge, the game says so.
- A raised road by a bridge no longer gains a pedestrian crossing that would be invisible in 3D.
- Manual driving is nimbler: cars, buses and trucks fit into sharper bends, and tilting a phone or tablet responds earlier and more strongly.
- The driving assistant also negotiates a sharp bend and a junction in its lane, also with a bus. When you turn towards the side road before a junction, it turns onto it even if you hold the wheel fully.
- The indicator no longer flashes on a straight road during manual driving when you are only straightening the car in its lane.
- Cars and buses driving by themselves pass sharp bends and junctions smoothly, with no jolting or bouncing.
- The Updates, Sound and Error reports windows now show correctly even when opened from the 3D view (before they stayed invisible and the game could not be controlled).
- Roads in 3D are easier to see at bridges and ramps: embankments shrink back before a lower road, on steep ramps the embankment no longer cuts through asphalt or lines, and back faces turned on trees, signs and props have correct lighting.

## [0.52.0] – 2026-12-26

Livelier manual driving: Driving assistant, easy stops, turning wheels, gentle rocking, indicators, driving sounds.

- When you drive a bus or truck, the place to stop by a stop, terminal or warehouse lights up on the road: amber on the way to it (with an arrow in 3D), and green when you stand well. Roughly is enough now, and at a stop also from the opposite direction.
- Figures who are only standing at a stop also get into a bus you drive, even when they are the only one in the world. They get out at another stop. Doors can be opened while rolling slowly up, and close by themselves after you accelerate once everyone has arrived.
- With a truck you can now load and unload crates at a warehouse yourself: just stand by the ramp for a moment, or tap the new crate button above the brake. Another tap sends crates the other way. If you drive off early, a crate on its way returns to its place.
- While driving you can switch on the Driving assistant at the top. It gently helps keep the lane and take bends, slows before an obstacle, barriers, red, a crossing and the car ahead, and eases off by a stop or warehouse. You still hold the accelerator, and steering more is enough for it to let you go where you want.
- Driving is livelier now: the front wheels turn with the wheel, the vehicle gently leans in a bend and signals by itself when turning at a junction, heading for a stop or warehouse, turning into a car park or fuel station, or stopping by the verge. The engine hums quietly, road, grass, snow and bridge planks each sound different, and off asphalt little puffs of dust or snow form behind the wheels. Bus and truck have their own horn, and a truck chimes quietly when reversing.

## [0.51.0] – 2026-12-26

Pleasanter manual driving: wheel, arrows and tilt while driving, and a new km/h speedometer with a colour bar.

- The steering wheel in manual driving is more forgiving now: dragging a finger sideways reliably steers the same way even in the lower part of the wheel, after letting go it holds the turn for a moment for a comfortable hand change, and the lower part of the accelerator pedal drives more slowly for gentle creeping.
- You can now drive without the wheel too: with left and right arrows, which smoothly add steering while held (a finger can slide from one to the other), or on a phone and tablet by tilting the device. Tapping the steering-mode button at the top right of the view switches between wheel, arrows and tilt even while driving, and the choice is remembered; with tilt, tapping the bar sets zero by how you hold it.
- Instead of four dots, a new speedometer shows speed in km/h during manual driving with a colour bar (red only near full speed) and an arrow when reversing.

## [0.50.0] – 2026-12-25

Faster traffic lights, a fixed camera behind the vehicle when driving yourself, and smoother big worlds with paths and fields.

- Traffic lights now alternate colours faster and after a while switch to the next arms by themselves even when nobody waits at the junction. Where a car or figure waits, it gets green without a long stand.
- When driving a car, truck or bus yourself in 3D, the camera now stays firmly straight behind the vehicle. The view button or C switches to the cab view and back.
- In bigger worlds with more paths, figure wishes and fields the game now runs more smoothly and jolts less; fine rows on distant fields hide in 3D from far away.

## [0.49.0] – 2026-12-25

A warehouse with a ramp for trucks, a transshipment point by the station and calm crate wishes at houses, gardens and playgrounds.

- The Roads menu gained a warehouse with a loading ramp for a truck. Once placed it has two crates on the ramp; a truck stops there and calmly loads or unloads crates. Buses pass the warehouse by. You can drag crates with Hand to a free place on the ramp and back. Older worlds convert automatically; after saving, an older game without warehouses will no longer open them.
- A warehouse near a station links up by itself as a transshipment point (shown by soft dots on the ground and a ring on the warehouse sign). With helpers on at the station, train and warehouse calmly pass crates between wagons and ramp, from where a truck takes them away and back.
- Houses, garden and playground now sometimes calmly make themselves heard with a bubble holding a crate (a gift at Christmas), when there is a crate in the world. Always only one place at a time and with no tasks or points at all; after placing by the door or gate the crate stays in the world, and the place only quietly welcomes it with sparkles and the joy of nearby figures.
- The current game version number is now visible straight away at the top right after opening the ☰ menu, with no need to open Updates.

## [0.48.0] – 2026-12-25

In 3D you can now drive a bus and a truck. Carry passengers or load two crates onto the bed.

- Bus and truck in 3D have a smoother rounded shape like wooden toys; the bus got full doors on the stop side and in winter has snow on its roof.
- Bus doors in 3D at a stop, and after tapping the door button, slowly slide out and apart, so you can see inside.
- In the Roads menu you will find the truck. On the map stop it by tapping the cab and drag crates onto the bed with Hand, or off it.
- When you add the first bus or truck, cars waiting at closed barriers stay standing.
- Older worlds convert automatically. After saving, an older game without trucks will no longer open them.
- The door button above the brake gets a gold rim at a stop and at the terminal. Once everyone has got on and off, close the doors and you can drive on.
- The arrival of another bus does not interrupt boarding your bus. The game saves its passengers even while you still stand with doors open.
- After loading, a car remembers whether it stood on a bridge or under it. When you finish driving it releases the train's tracks.
- You can also drive over a level crossing with a switch. Barriers and other cars wait also for a train on the branch. When a car is already on the tracks, the train lets it cross.

## [0.47.0] – 2026-12-24

In 3D you can now drive a car yourself with wheel and sliding accelerator – on roads, meadows, bridges and level crossings.

- In 3D you can drive a car yourself: in the car's cab tap the larger steering-wheel button on a green background. The accelerator is sliding (higher finger, faster), beside it the brake and reversing. The car drives on a meadow too, only gently leans on houses and trees, crosses a bridge over water, passes under a high bridge and crosses tracks only at a level crossing. When barriers close around it, it creeps away by itself.
- When cars or buses stand in each other's way, after a while they slowly pass each other and drive on.
- Cars and buses now clear a level crossing better, so a train is not held up because of them.

## [0.46.0] – 2026-12-22

Watch the sky from a balloon by day and night, and view the Sun safely through a solar filter.

- You now watch the sky from a balloon just above the roofs, clear of houses and trees. Tap the landscape and the balloon slowly floats there.
- Sky watching also opens by day, with a little sun on the button instead of a star. The Sun is bigger in the daytime sky, easy to find.
- The telescope can show the Sun: put on the dark filter first, then its surface with spots shows. The red button shows a large Sun picture. The surface is made of real NASA images from summer 2026, so on other days the spots are only illustrative.
- The Sun gained an eclipse button in the atlas, taking you to 12 August 2026, when the Moon covered the Sun.
- Figures walk on paths more reliably: a path can no longer be drawn across a garden or playground fence (the game quietly refuses and suggests going round to the little gate), and a garden or playground cannot be placed or turned so that the fence cuts a path. Paths that touch at the ends now also join into a T and a bend, a figure also gets home to a house further from the path, and placed on a road or tracks it walks to a nearby path by itself.
- New picture icons and thumb zones: in 3D there is one row of buttons at the bottom; on the left, in an oval pill: bird's-eye view and followed vehicle; turtle = slower, hare = faster, and the Weather button has a little window showing the weather outside right now.
- While watching the sky, at the bottom left there is Back and above it the picture atlas book; on the right, under the compass, are constellations with three states (off, lines, lines with pictures), highlighting, telescope and Moon calendar. The same bottom Back is in the telescope too.
- A bus and car no longer block for ever in a sharp bend or at a STOP sign: cars keep clear better of a turning bus, and when two vehicles do stop each other, after a while they calmly pass each other and drive on.

## [0.45.0] – 2026-12-20

Spring, summer and autumn now have much more calm music, and an update can be installed even if the world cannot be saved.

- Spring, summer and autumn have much more music: in each season 11 to 12 calm tracks now alternate instead of four, and six new ones joined the all-year list. Winter and Christmas music stays the same.
- An update can now be installed even when the layout cannot be saved; the original world stays preserved and the game warns about it in advance.

## [0.44.0] – 2026-12-19

Find planets in the picture atlas, have them shown in the sky and look at them closely in the telescope.

- Sky watching gained a picture atlas: tap the solar-system button on the left and at the bottom the Sun appears, all eight planets in order from the Sun, the Moon, Polaris and the Pleiades. Tapping a picture slowly turns the view to where the object is. An eye, horizon or little cloud picture hints whether it is currently visible.
- From the atlas every planet, the Moon, Polaris and the Pleiades can be opened straight in the telescope – newly also Uranus and Neptune, which cannot be seen with the naked eye. We never look at the Sun through a telescope – the atlas warns about that.
- The telescope gained a button with a planet picture: tapping switches between the real view, where the planet is only a small dot, and a large picture.
- When an object is not visible right now, the clock button finds a good time for watching. The sky moves there only when you tap it.
- A new button with Saturn in a target circles visible planets, the Moon, Polaris and the Pleiades directly in the sky; another tap also adds their names. The compass shows the direction to the chosen object.

## [0.43.0] – 2026-12-19

Build automatic traffic lights for cars and pedestrians, and view the sky on any day.

- The Traffic menu gained Traffic lights: tap a junction with three or four arms and the game itself builds traffic lights that switch colours by themselves. Cars and buses stop at red and at nearby crossings the little pedestrian figures light up too – figures wait for green and cars let them cross. Traffic lights show on the map and in 3D, and in winter they have snowy caps.
- On first launch the game starts right now outside: today's real season, today's date and the real time of day – and at night it does not switch back a day around midnight. You have the same choice any time in the Weather menu with the "Now" button (top left in the panel, with a picture of a window outside and clocks): the button switches everything to the real outside, and the button shines gold while "Now" applies. The season choice still works as before (land and sky switch at once to the chosen season), and manually choosing part of the day after "Now" still leaves today's real date.
- Sky watching gained a Moon button under the telescope: tapping opens a strip with the date and you can view the sky and Moon phases of another day – with arrows, by dragging along the colourful year strip, with season pictures, or by returning with the "Today" button. The chosen day stays active even after returning from watching until you yourself change the season or turn on "Now".
- The sky with the "Today's date" choice now reckons with summer time even on a device set to a time zone other than Central European.

## [0.42.0] – 2026-12-17

More reliable controls while watching the sky, and extensive internal maintenance of the game.

- After returning from sky watching to the cab, the button for returning the view forward shows again.
- A finger held on the screen when opening sky watching no longer blocks further turning of the view in the cab.
- Opening sky watching with the little star and returning are more reliable also with multi-touch.
- Internal changes to the game, more automated tests and improvements to development tools.

## [0.41.0] – 2026-12-15

Explore the real night sky, discover constellation pictures and watch the Moon and planets in the telescope.

- Sky watching was added in 3D: in the evening or at night tap the golden star on the right and look around the real sky above your landscape all round to the zenith. Two fingers zoom, an arrow returns you exactly where you were playing. Trains meanwhile keep running.
- Constellations can be discovered by touch: tap Leo, the Great Bear or Orion and a beautiful picture gently appears on its stars. The Moon, planets and brightest stars can also be chosen.
- A small compass shows the cardinal directions, and tapping north finds Polaris.
- The telescope shows the Moon with craters, Jupiter with its four moons, Saturn with rings, Venus and the sparkling Pleiades. Tapping a planet opens its large picture. The telescope never looks at the Sun; its eyepiece closes before it.
- Parents can turn on small object names and spoken Czech names ("That is Leo.") in ☰ → For parents → Sky. Both are off by default. The compass can also be turned off there.
- Fixed tapping a snowman built right beside a Christmas snowman: it now leans over and can be carried away.
- Figures no longer stand on top of each other and do not get stuck at house doors.
- Cars and buses no longer get stuck at a junction with a short branch.

## [0.40.0] – 2026-12-14

A real Milky Way and planets with natural visibility by twilight, Moon and weather joined the 3D night sky.

- A real Milky Way stretches across the clear night sky, changing with date, time, season and place, making night train rides even more picturesque.
- In their real places in the sky, the planets Mercury, Venus, Mars, Jupiter and Saturn shine with natural differences in brightness and shades; Venus glows as the Morning Star before dawn and the Evening Star after sunset.
- Stars, planets and the Milky Way smoothly appear during twilight and vanish at daybreak, are gentler at full moon, and recede in fog, rain or heavy snowfall.
- In the parent settings (☰ → For parents → Sky) the Milky Way and Planets can each be turned on or off at any time; the classic sky stays unchanged.
- The whole astronomical sky works completely offline and keeps running smoothly on weaker tablets and devices without their own shaders.

## [0.39.1] – 2026-12-14

Fixed frozen buttons in 3D: the menu, settings and view buttons respond reliably to touch and mouse again.

- In 3D the Sky, Sound, Updates and Error reports settings now respond reliably to mouse and touch, the camera does not travel under them, and the bar works at once again after closing.
- Buttons in 3D – Weather, the bird's-eye and cab views, turning and vehicle speed – respond to touch like the mouse and do not accidentally switch the hidden map.
- When a finger or mouse is lost on the way (app switch, two buttons at once), controls repair themselves at the next press instead of freezing for good.

## [0.39.0] – 2026-12-14

Real Sun and Moon with phases are in the sky, Morning is new, and optional automatic day and night with moonlight.

- In 3D the Sun and Moon shine in their real places in the sky, and the Moon gradually changes from new through crescent to full, just as outside.
- New Morning mode: at dawn the landscape turns pink and lamps and windows still shine for a while.
- The Automatic button lets the day slowly flow from morning through day and evening into night and round again. Manually choosing Morning, Day, Evening or Night turns it off any time.
- Day length can change with the season: long bright evenings in summer, long nights in winter.
- The night landscape is more picturesque in 2D and 3D: cold blue night, windows with frames softly and warmly lit, lamps, trains and cars, and readable tracks and paths. At full moon the night is silvery brighter, at new moon darker, but still playable.
- Moonlight glimmers on ponds at night.
- Day phases are switched by one row of pictures in the Weather menu. In 3D the same button is at the top right, from above and in the cab, and also switches the season.
- Parents will find advanced settings in ☰ → Sky: automatic day length, time source (game, real, own date), place on Earth, Moon and star style, and sunrise and sunset and Moon phase for the shown day.
- Everything works with no internet and stays smooth even on weaker tablets and phones, including devices without support for their own shaders.

## [0.38.0] – 2026-12-13

Night mode is new, and a real night sky with more than 5,000 stars that change with season and time.

- The Weather menu now has a new Night mode beside Day and Evening: a picturesque dark-blue night landscape in 2D and 3D, where lamps, house windows and train and car lights still shine and landscape and building stay readable.
- The 3D night sky shows more than 5,000 real stars of different brightness and natural colour shades, changing with season, date and night hour; the first brightest stars appear already at evening twilight.
- In the Weather menu you can switch any time between the astronomical and classic sky; in 3D there is also a discreet collapsible panel for trying season, night hour and star style.
- The starry sky works completely offline with no internet access and is optimised for smooth running even on weaker tablets and devices without their own shaders.

## [0.37.0] – 2026-12-13

Seasons can change by themselves, the roundabout spins up with an arriving figure, and playground and garden are entered by the gate.

- Seasons in the Weather menu can now change by themselves: the Auto button lets landscape, trees and figures pass from spring through summer and autumn to winter and back. Tempo (fast, normal, slow) is shown only while Auto is on; manually choosing a season turns the automatic mode off.
- When a figure comes to the roundabout by itself and sits down, the roundabout spins up and slowly stops again, in 2D and 3D.
- Figures now always walk to a playground and garden through the gate in the fence instead of across it, and leave by the gate the same way.

## [0.36.0] – 2026-12-12

Figures and animals walk in 3D, bridges are lower and a tablet has fewer hitches.

- Figures and animals in 3D now walk: legs and paws move while walking, and on stopping a figure smoothly settles back to rest. At a distance they stay at rest as before, so the game stays brisk.
- On a Galaxy Tab A7 there are fewer regular hitches in 3D when figure wishes refresh.
- On a Galaxy Tab A7 the 3D view from above is smoother: it is drawn a little more softly, while the cab stays sharp as before.
- Bridges in 3D are lower and ramps shorter: a train over another track need not climb so high, and roads with track over a lake lead lower, still high enough above a boat with passengers and a raised mast.

## [0.35.0] – 2026-12-11

All 18 figures dress for the season in 2D and 3D, with winter and Christmas extras. Trains no longer overrun a short branch.

- All 18 figures dress for the season in 3D and on the map: jackets, sweaters and vests in spring and autumn, short sleeves for some in summer, coats, scarves, knitted hats and gloves in winter, and warm tights with a skirt. At Christmas they wear a Christmas hat, the railwayman too. Clothing colour, hairstyles, glasses and other distinguishing marks stay the same.
- A train on a short branch by a switch no longer runs past the end of the track, and the world can be saved. A set straddling a switch still passes whole onto the longer chosen branch.

## [0.34.0] – 2026-12-10

Animals in 3D look like hand-painted wooden toys, and the view from their eyes is more natural.

- Rabbit, cat, dog, turtle and deer have a new look in 3D: hand-painted wooden toys. They stand directly on the ground, footbridge and pier, and fit side by side in vehicles.
- The view from an animal's eyes is at its natural height: a turtle looks low by the ground, a deer higher, also while moving.

## [0.33.0] – 2026-12-10

Smoother 3D play, especially in worlds with playgrounds where figures play, and with sailing boats.

- Play in 3D is smoother, most in worlds where figures play on playgrounds or boats sail on water. It helps a little also at railway level crossings and waiting trains. The look of the game and the map do not change.

## [0.32.0] – 2026-12-09

Figures have different faces, hairstyles and clothes, and with many figures the game is smoother in 3D and on the map.

- Figures have different faces, hairstyles and clothes, and remember their look through saving, travel and Undo/Redo.
- With many figures the game is smoother in 3D and on the map.

## [0.31.0] – 2026-12-08

Figures in 3D look like hand-painted wooden toys, and a bus no longer gets stuck in a short dead-end branch.

- Figures in 3D have a new look, hand-painted wooden toys: a bigger head with painted eyes and pink cheeks, a tunic with cream trim and gold buttons, and rounded little shoes. In wagons, cars, buses and on the boat they sit as before, and still wear a Christmas hat.
- A bus no longer drives into a short dead-end branch where it could not turn round, and does not get stuck there with its rear in the junction together with a waiting car.

## [0.30.0] – 2026-12-06

A Grid with 45° angles for diagonal streets and buildings, and inserting crossings with one tap.

- Grid has a third state: tapping switches off, right-angle grid and grid with 45° angles. Roads, forest roads and paths can thus go straight also diagonally, pavements by roads follow them, and houses, gardens, playgrounds and lamps turn along a diagonal path. An older Grid setting stays preserved.
- Pedestrian crossings with one tap: with the Path tool tap a road between pavements (or before a house door or garden gate) and on lifting your finger a zebra with a little path to the other side appears. While your finger rests, a preview shows; dragging draws a path as before. A crossing can be deleted with the Eraser or brought back with Undo.

## [0.29.0] – 2026-12-06

Building aids (Grid, Magnet, pavements by roads), a winter snowman with a walking snowman, following figures in 3D, and traffic fixes.

- Building aids Grid and Magnet (above the Undo and Redo buttons, the game remembers the setting): Grid helps draw regular streets and line up houses, gardens, playgrounds and rows of lamps. Magnet pulls a house, garden or playground by its entrance to a path (while building and moving with Hand), brings a garden up to a house from behind or the side, and by a path adds a short access path. Lamps also snap to paths.
- Pavement by a road: with the Roads tool a button adds a pavement on one or both sides of the road, joins it at junctions and leads it over a stream on a wooden footbridge. Dragging along an already laid road completes the pavement; one Undo step brings it all back.
- Snowman and Walking snowman in winter: the Places menu gained a snowman (on tapping it leans over and jingles; outside winter it melts into a puddle with a hat and carrot). The People menu gained the winter Walking snowman, who walks, rides in vehicles and on a boat, and responds to touch.
- Following figures and animals in 3D: choose them among the vehicles or by tapping in the landscape, and watch closely from behind them and from their eyes (their own head, bubble and obstructing bodywork or mast hide in the first view).
- Brisker building and repairs: drawing roads by bridges responds faster, the Weather menu has no empty space under the light choice, a figure stops before a deleted path and after Undo does not look for a vanished house, and a bus and cars no longer stick in a kinked bend of a dead-end street.

## [0.28.0] – 2026-12-05

Christmas mode with decorations and a snowman, seasonal music with sound settings, softer smoke and steam, and road fixes.

- Christmas mode: in winter in December a star button appears at the top left. Once on, stations, houses, depots, landscape and cargo are decorated for Christmas; in the evening the decorations shine.
- Christmas mode: by the playground and cottage stands a snowman you can tap (it leans over and jingles). Figures wear red caps, white smoke rises from chimneys of inhabited houses, and little bells ring when the mode is turned on and when a train sets off.
- Music changes with the season: spring, summer, autumn and winter have their own tracks, and in December in winter a Christmas list with carols sounds. Track-list choice, music and game-sound volume and turning music off are in ☰ → For parents → Sound.
- Smoke from chimneys of inhabited houses and steam from locomotives (2D and 3D) are softer and irregular, and at a locomotive are governed by driving speed.
- The game no longer freezes when erasing a road where several sections closely overlap.
- A nearly straight continuation of a road stays joined at a junction even if it starts just beyond it.
- A short section of road returning to the main road no longer arises as a twisted stub on which a bus would stick.
- Cars leaving a bus turning loop more smoothly clear the way for vehicles behind them.

## [0.27.4] – 2026-12-04

Smoother traffic and figure behaviour: cars no longer stick in sharp joins, and figures wait more calmly after playing and sailing.

- A figure who is playing and wants home but no path leads there yet stays in place and does not keep getting up; after getting off a boat it no longer heads straight back to the same pier.
- A car left off the road after a piece of road was deleted no longer blocks cars on neighbouring roads.
- Cars no longer stick nose-to-nose where a loop or road joins another road at a very sharp angle.

## [0.27.3] – 2026-12-04

Cars pass sharp junctions more smoothly and stick in them less.

- Cars turn better at sharp junctions and no longer stay standing just before the stop line.

## [0.27.2] – 2026-12-03

Cars pass junctions with signs more smoothly and stick less in queues.

- On a side road cars no longer needlessly wait for a car from the main road that turns elsewhere without crossing their way.
- Cars extricate themselves better from tight bends and queues before a junction, and do not hinder each other when turning.

## [0.27.1] – 2026-12-03

Technical release with no changes in the game: packages are now built and signed on GitHub.

## [0.27.0] – 2026-12-01

A new view from the boat, the camera behind a sailboat looks straight, and World sharing is safer via its own server.

- The camera behind a sailboat in 3D looks straight behind the boat, no longer diagonally from the side.
- New view from the boat: as with other vehicles the view button switches inside, and you sail with the bow ahead of you.
- For parents: World sharing goes more safely through the game author's own server; the game no longer carries any access key. Once World sharing is off, nothing more is sent.

## [0.26.1] – 2026-12-01

A clearer bottom bar with a new Water menu, unified Railway and Places, and fixed category icons.

- The bottom bar has four visually separate blocks: Hand; transport and paths (Railway, Roads, Traffic, Water, Paths); world and life (People, Places, Nature, Weather); and Undo/Redo.
- Railway joins tracks, repairs, eraser, crossing, tunnel, bridge, trains, wagons, stations and depot into two clear rows; Roads are arranged just as clearly.
- The new Water menu joins stream, lake, pond, eraser, boat and pier; Places joins little houses, playground, garden and lamps, and Nature stays purely for dry land.
- Signs carry the name Traffic with a new picture of a pair of signs; the main buttons of all groups keep their fixed category picture.

## [0.26.0] – 2026-12-01

Cars give way from the right at junctions and follow signs, figures find their way more easily, and piers can be built in more places.

- Cars and buses at junctions give way from the right. When they arrive from all sides at once, after a while one of them goes first. Before a junction where it must wait, it brakes smoothly.
- Figures look for reachable destinations and can wish to travel by train or bus.
- More piers can be placed on a lake, and they can be turned along the bank more easily.
- A new Signs button: at a junction you place a main road on it (another tap turns it), a STOP, or remove them with the eraser. Cars from a side road give way to the main road; at STOP they stop first. In dense traffic on the main road they also pass from the side after a while.
- A car turning left gives way to oncoming cars going straight or right; in dense oncoming traffic it passes after a while.
- A car waiting at a junction shines with brake lights, and flashes its indicator when turning, in 2D and 3D.

## [0.25.0] – 2026-11-30

A sailboat also sails on streams, passes in new ponds, sails under raised bridges and shows an hourglass while waiting.

- A sailboat also sails on streams: place it on a stream and it sails along its axis, chooses a branch at a fork, and at a dead end calmly turns round.
- When a stream flows into a lake, boats can smoothly sail into the lake and back into the stream.
- A new pond on a stream gives two sailboats more room from each other and from the bank when passing. A boat in a pond can also wait.
- Boats keep room at crossings and at a stream mouth. They sail into an occupied lake only once it clears.
- A world can have up to 16 ponds; interrupted erasing returns also a pond on a stream.
- Footbridges, road and rail bridges over a stream are higher. A sailboat lowers its mast under them in 3D and raises it again after passing.
- Trains and cars climb to bridges over a stream on a longer, gentler ramp, and wagons lie on the tracks with both axles. A short track ending by a bridge stays up on a support instead of a steep drop.
- A boat safely sails under a diagonal footbridge. A pond needs free banks, and a crossing, stations and depot room behind a bridge ramp. New water or a new stream will not raise a bridge into a station's, depot's or crossing's way.
- A road or path along a stream no longer blocks a boat's way.
- A boat waiting for its way to clear shows an hourglass.

## [0.24.0] – 2026-11-29

A sailboat carries two passengers on a bench, draws a wake, shows a little flag in 3D, and can be followed from behind the stern.

- A boat carries up to two passengers. They sit side by side on a bench at the stern, in 2D and 3D, looking towards the bow.
- Waiting figures board gradually while there is room on the bench. On a full pier the rest stay on board until room frees up.
- A sailboat in 3D carries a small flag in the colour of the destination pier when it sails for a passenger or carries them.
- In 3D tapping a sailboat switches to the view from behind the stern: the camera travels behind it and you see sail, both passengers and flag. Dragging looks around, and an arrow returns the view forward.
- A sailboat is in 3D in the vehicle list, and chooses that view from it by itself when there is no train or car in the world. Its set-off or anchor button works outside winter.
- A wake is drawn behind a boat also while it sails for a passenger or carries them.

## [0.23.2] – 2026-11-29

A smoother 2D map with no regular hitches, clearer wish bubbles, 3D loading progress and smoother cars leaving a car park.

- The 2D map is smoother: regular short hitches by lakes with piers and changing figures vanished, and zooming burdens graphics less.
- Nearby figures share the same wish bubble, and different wishes spread out better.
- Zebras at diagonal crossings over a road are now drawn as steps along the path direction (in 2D and 3D), and cars stop before the crossing's full width.
- When opening the 3D view a card shows preparation progress, and long paths with several loops no longer stick 3D loading.
- A car reversing out of a car park returns to its bay and waits a while when another vehicle approaches meanwhile. A car already standing close in front of a bus (for example in a saved world) now sets off, and the queue behind it does not stay standing.

## [0.23.1] – 2026-11-28

The bird's-eye view in 3D is smoother and sharper on a Moto G73 phone, and ground shadows complete faster after opening 3D.

- On Moto G73 phones the bird's-eye view in 3D is smoother and sharper: house and tree shadows are painted on the ground instead of sun shadow, while the cab keeps sun shadow.
- Painted ground shadows complete about a second after opening 3D instead of several seconds.

## [0.23.0] – 2026-11-28

Figures travel by train, bus and boat with changes by themselves, have clearer bubbles in 2D and 3D, and 3D opens faster.

- Figures now walk by themselves from garden, playground, home or boat to a stop, station or pier, ride by bus, train and boat (including changes), then walk to their destination on foot.
- Thought bubbles above figures have the shape of a cloud with rings directly above the head; on a journey with a change they show the connection with a coloured stop flag and an arrow to the destination, and in a crowd at a stop they automatically stack vertically so they do not overlap. In 3D they are drawn as readably as on the map and turn towards the camera.
- After getting off a train or bus a figure can also wish to go home; a passenger with no destination gets off at the nearest stop.
- The evening glow of a bus's rear lights on the map now shines exactly on its rear lights instead of inside the bodywork.
- Buses and cars no longer stick at a sharp junction with a gentle bend when one vehicle waits close beside another departing vehicle.
- In 3D a tunnel hill at a low sun no longer has dark jagged stripes; the shadow into the opening and onto the ground stays.
- On tablets with painted shadows 3D opens faster: ground shadows are drawn within a few seconds of showing, and evening shadows are prepared only when switching to evening, with no picture hitch.

## [0.22.1] – 2026-11-26

Faster 3D: after building, the landscape redraws about three times faster.

- In 3D the landscape redraws faster after a world edit: about three times on a tablet, in a big world in just over a second instead of three.

## [0.22.0] – 2026-11-25

Paths gained zebras, track crossings and footbridges, figures reach a pier, and 3D bridges adapt to the surface below.

- A figure by a little house, on a path or meadow, and after arriving by train or bus, can show a sailboat bubble and walk along a path to a pier by itself. From the pier it steps over planks to the bank by a playground, garden or home, and never shortens its way across water.
- Sailing is offered only where it works: in winter, with no boat, no second pier or a full pier the bubble vanishes and returns later. In 3D a gold ring shows on the pier planks when sailing works; tapping there sends the figure there.
- Paths merge on the map into clean junctions and join also into the middle of another path. No grass, flowers or trees grow around them (in 2D and 3D), and in 3D they lie under a road so asphalt does not cover them.
- Figures walk more smoothly with no sideways jolting; in 3D they turn in the walking direction and hop lightly with each step.
- Where a path crosses an asphalt road, a zebra appears – a car and bus slow and stop before a crossing figure. Over ground tracks leads a wooden pedestrian crossing, where a figure waits for a passing train.
- Over a stream leads a wooden footbridge with planks and a railing, snow-covered in winter. A path cannot be drawn across a deep lake; an older world with such a path stays passable along the bank.
- In 3D bridges adapt to the surface below: over a stream they are low with a short ramp, over a path, road, lake or another track they stay high enough for a figure, bus, sailboat and train. In a tight space the ramp shortens only to a safe height; a road bridge over a lake rises above a sailboat's mast and stands on pillars.

## [0.21.0] – 2026-11-24

Two piers on a lake and a sailboat carrying figures between them; tap toggles waiting/sailing, Hand moves it.

- **Pier** is in Buildings: two piers with different little flags go on a lake, with figures on them. A figure on the planks chooses the second pier, shows a boat bubble with the destination flag, and waits for the boat.
- **Boat** is in Buildings: tap a lake and a sailboat is placed on the water; the game refuses dry land or the bank's edge. When a figure waits on a pier, the boat picks it up and carries it to the pier from the flag; it works waiting or freely sailing, returning to the chosen mode after landing.
- After landing a figure does not immediately want back. Carrying, the bin, deleting piers, winter, pause, saving and Undo/Redo do not lose it; automatic driving does not interfere with Undo/Redo.
- **Two modes**: anchor means waiting, ripples free sailing. A short tap on the boat alternates them, dragging carries it also to another lake.
- A boat sails by itself, turns slowly, avoids banks, and calmly stops in narrow or impassable places. While sailing it draws a fine wake that vanishes by the bank and at a distance.
- The hull stays on water even in sharp bends and when turning; when a lake vanishes under the eraser, the boat stops at once. Only one sails on a lake; saved set-off sailing continues after loading.
- While dragging, its preview stays valid on its own place too; a boat is no obstacle to itself.
- Carried to another lake, it does not continue along the old route: it looks around and sails on the new one.
- A lake drawn either way accepts a boat now; a turning wake no longer spills over the bank, even if its phase changes while sailing.
- When a world saves while a boat waits for a way, after loading and Undo/Redo it waits as long and decides the same.
- In winter a boat stands on the ice like a portable toy; in spring it sails again. Position, direction and mode are saved and come back with Undo.

## [0.20.4] – 2026-11-22

Smooth ballast bed and rails in bends, picturesque track surroundings and figure wishes.

- Figures standing on a path or elsewhere on the ground now also come up with wishes: they show a free playground, garden, or the way home. After a slide they no longer stand at the exit, but step aside.
- A wish bubble stays visible also while walking to it, only paler so it disturbs less.
- A bubble points only to a playground or garden with room free. When full, a figure by the door or after arrival shows no wish, and a passenger does not immediately travel back by itself. Another figure by the door does not take an occupied house as its own, and a walking figure does not take a house just by passing it.
- Tracks have more picturesque surroundings: pebbles, tufts of grass and tiny flowers lie by the tracks, on the map and in 3D.
- Ballast under sleepers in 3D has a clearer texture; in bends it joins with no green gaps, and is drawn also by lamps.
- Rails in bends join smoothly; no ballast or meadow shows through between sections any more.

## [0.20.3] – 2026-11-22

Smoother 3D bird's-eye view: economical distant woods and a calm surface of lakes and rivers when zooming.

- Distant woods in 3D are drawn more economically: inside dense groves are tiny simplified trees, while edges, gaps and all trees up close stay real. On a tablet a wide and closer 3D bird's-eye view is smoother, and the look stays preserved.
- The surface of lakes and rivers in the 3D bird's-eye view is calm while zooming out and in; before, light and dark stripes washed over it.

## [0.20.2] – 2026-11-22

Smoother 3D view: regular hitches removed when drawing the landscape.

- In 3D the picture no longer jolts with regular hitches when looking at the landscape; it showed most on a tablet.
- Big worlds with extensive woods are drawn faster in 3D: at a distance there are fewer trees inside dense woods, while wood edges and all trees up close stay.

## [0.20.1] – 2026-11-21

Figures reach a path also across open countryside, and find their way also to a more distant playground or garden.

- Figures also try to reach a more distant reachable garden or playground when no path leads to a nearer place.
- A figure with a wish can walk to a nearby path across open countryside, also from a station or stop.
- When someone occupies a figure's destination, it stays nearby after arrival and does not jump to a distant building.

## [0.20.0] – 2026-11-21

Draw your own lake and ride through a more picturesque 3D landscape.

- In the Nature menu you can draw a lake in one stroke. When you return near the start, the game joins the banks with an arc.
- Ponds and lakes in 3D have gently rounded banks, even when ice covers them in winter.
- Colourful patches on a meadow in 3D have a more natural, irregular shape instead of regular circles.
- Fields in 3D have marked furrows and slightly irregular rows; roads have a narrow dusty verge.
- Tree trunks in 3D have a more natural shape: a little wider at the ground, gently narrowing upwards, with a subtly varying shade. It shows most from the cab and from a car.

## [0.19.1] – 2026-11-21

Smoother 3D in fog on a tablet.

- In fog, 3D runs more smoothly on a tablet: the picture is a little softer in fog, because fog hides details anyway.

## [0.19.0] – 2026-11-21

A smoother big town with many cars, and a painted meadow in 3D smoothly passing into the distance.

- A big town with many cars runs more smoothly on a tablet: at a slower frame, traffic is reckoned in one longer step instead of two, so the game does not needlessly slow itself down.
- The landscape in 3D got painted areas: a meadow is no longer one green surface, but colourful patches that change with the warmth of the land and nearness of a wood.
- The green board the world stands on can no longer be recognised: the meadow smoothly passes into distance and horizon, with no straight edge.

## [0.18.0] – 2026-11-20

Cars sometimes refuel at a new fuel station. After loading a layout, figures walk where they were headed.

- A new fuel station in the Roads menu. A passing car sometimes stops at the pump and then drives on. In 2D the station has a translucent canopy. After tapping the pump, the hose hops and the attendant waves. A station needs free space away from tracks and level crossings.

- A figure who was walking on a path does not stay standing after saving and loading the layout: it continues to the same destination (playground, garden, house, platform). The same applies to Undo and Redo.

## [0.17.1] – 2026-11-19

Figures walk home along a path, get off also on a full platform, and do not stand inside each other.

- A figure who after a while playing on a playground or in a garden starts to want home walks to the house by itself along a path, if one leads from playground or garden to the door. With no house belonging to it, it finds a free house and moves into it.
- Passengers get off also on a full platform: they then stand where there is room, and get out of train and bus.
- Garden: a figure finished with watering stays in the garden and after a while also shows it wants home.
- Undo brings back a crate of produce a figure took on the platform.
- When a figure reaches a playground and someone already took the place, it chooses another free one or steps aside; figures do not stand inside each other.
- A figure does not take a crate of produce when a child is just doing something; its Undo thus does not lose work in progress.

## [0.17.0] – 2026-11-19

Paths, figure stories with a bus, parking cars, fruit in the garden and new tracks for every season.

- A new Paths menu with Path and Eraser: paths are drawn between buildings, are saved, and while drawing circles show where the start and end can join (platforms, doors, gates, path ends).
- A figure with a wish (playground, garden, home, another station or stop) after a while walks by itself along a path leading to both it and the destination; from a platform a path a bit further on is enough.
- Figure stories also work with a bus and turning loop: stops, turning loops and stations have flags of their own colour, and a figure gets on and off at its destination.
- Cars sometimes park by themselves, stand a while and reverse out. At a level crossing a blocked car can reverse out and let the train through; oncoming vehicles do not stick in a bend.
- Fruit trees in a garden ripen and are watered; tapping the fruit drops a crate of apples. A figure or animal takes a crate on a platform.
- New tracks Spring Morning, Golden Leaves and Snow Bells; music switches to the season's track when the season changes.

## [0.16.0] – 2026-11-19

Stations have flags, figures travel by train on a wish and wave at passing trains.

- Every station has a little flag of its own colour on the roof (2D and 3D). A figure on a platform from which a track leads to another station shows a bubble with a station and a flag in the destination colour. When a train stops there, the figure gets on (even without helpers) and gets off at the destination station. Whoever gets off at the destination then wishes for a playground or garden (if in the world), for a child to carry them there. The journey destination is saved. A journey is only a wish: a child can carry a figure anywhere else at any time.
- A figure or animal on a platform, a figure on a bench on a playground, and a rabbit in a free place wave (hop and rock) at a train passing by; a standing empty wagon rocks in 2D. This happens rarely, at most one at a time, only in the visible part of the world and not during pause, drawing or carrying.
- A road can also join to a short piece of road left before a bus turning loop; the turning loop no longer turns red during that.

## [0.15.0] – 2026-11-19

Helpers at a station, a train driving by itself, and smarter cars: they slow behind slow ones, in bends, and overtake.

- At a station with automatic departure a badge with a waving figure appears beside the clock. Tapping it turns on the helpers: when a train stops, passengers get out of wagons onto the platform and people and animals from the platform get into empty wagons. The train waits for them; manually stopping a train always applies. Turning on is saved.
- Cars travel behind a slower vehicle at its speed and keep their distance (for example behind a bus). They slow into bends according to how sharp they are, and brake before turning at a junction. When the way is straight and oncoming traffic is free, a car overtakes a slower vehicle. On a forest road cars rock a little less in 3D.
- A train can drive by itself: after tapping a train, a fourth loop button appears beside the speed buttons (the same in the vehicle row in 3D). A train with it on sets off, waits ten seconds at a station and at the end of the track, and drives on, turning round at the end of the track. When you stop it by hand, it stays standing until you tap it again. A green loop on the locomotive shows it drives by itself; it is saved.

## [0.14.0] – 2026-11-18

A roundabout, figures' way home, growing carrots in a garden, a forest road by bridges, and a new FPS switch.

- A forest road behaves correctly by a bridge and at an asphalt junction: dirt does not cover the bridge deck or junction, in 3D it drives up the ramp together with the road, and cars do not slow there.
- In ☰ → Look and performance there is a new FPS switch: top left it shows FPS and in 3D also the size of the 3D picture as a percentage of the screen. The device remembers it.
- On a playground is a small roundabout: it spins up by tapping or dragging, stops slowly by itself, and carries a figure on it.
- A figure you touch answers with a small movement and sound; different every time.
- In 3D a figure can also be sent into a free house: tap its door and it goes inside.
- A figure who after a while playing on a playground or in a garden starts to want home shows a bubble with a little house (in 3D too, with a house picture). Carry it back to the door and it vanishes inside.
- A bubble shows its own house: as soon as a figure stands before a house, that is its home.
- Wishes alternate: a figure gradually wishes for a playground and a garden, not always the same thing.
- Beds in a garden grow by themselves: a sprout, little leaves, then ripe carrots. Water helps them, but is not needed.
- You pull ripe carrots by tapping a bed, and a crate drops out, which you carry away by train, car or bus.
- In 3D you can tap a carrot, and a crate shows that something is in it.
- A road can be joined to a bus turning loop: it joins to the approach road a little before it, and the turning loop no longer turns red during that.

## [0.13.0] – 2026-11-17

Vehicles can speed up and slow down, a bumpy forest road arrives, and figures move in 3D by tapping.

- Oncoming cars and buses no longer stop each other in a sharp bend; they pass each in its own lane.
- Cars and buses drive into a turning loop also with a stop occupied, and wait behind a bus in the loop instead of standing before it.
- Older bridges with their "own river" join to streams on loading: water under a bridge now joins smoothly and has no cut-off banks.
- In 3D you can tap a figure or animal: it hops. Tapping a swing, or a child on it, sets it rocking.
- In 3D a figure can be moved without dragging: tap it, gold rings show by free places (swing, slide, bench, bed), and tapping one sends it there. There it plays as in 2D.
- Every vehicle can be sped up or slowed down: tap a train or car and beside the eye Slower and Faster buttons appear (five steps). The same buttons are in the vehicle row in 3D; speed is saved.
- A new Forest road in the Roads menu: drawn like a road and joins to it, but brown with ruts and stones. Cars slow on it and in 3D rock on the bumps (snow-covered in winter).

## [0.12.0] – 2026-11-17

Figures walk into houses and water in the garden, a swing rocks by itself, and lamps stand on a playground.

- Carry a figure or animal to a little house: it walks to the door and vanishes inside (one resident, open door). Tap the house and it comes out; a resident travels with the house, and after deleting a house stays on the meadow.
- A figure before a house shows a bubble with a playground or garden, but only when such a place is in the world. Zooming out, the bubble grows.
- In a garden a figure on a bed slowly walks round the bed with a watering can and waters it (in winter it only strolls); it sits on a bench.
- On a playground a figure on a swing rocks by itself for about eight seconds, and sitting on a bench works too.
- Lamps on a playground have three bases, two by the little trees and one by the bench: they snap on, travel with the playground, and shine in the evening.
- In winter water is frozen: streams and lakes have light ice with cracks and sparkle in 2D and 3D.

## [0.11.4] – 2026-11-17

A turning loop, car park and bus stop behave the same towards roads in both building directions.

- A turning loop and car park will not be built where another road already leads, and a road will not be drawn through them. Before, this applied in only one direction.
- At a bus stop a road can be built closer: only the platform and its sides hinder, not the road it stands by. A branch from a road must start further than a bus at a stop creeps, and an unsuitable place is tinted.

## [0.11.3] – 2026-11-17

Roads are drawn more calmly, and a blocking obstacle is tinted red.

- While drawing, a road smooths into a calmer curve and an almost straight drag is straightened. House and road keep the same distance regardless of building order.
- When a road cannot be built, the obstacle (house, stop, lamp, station, tunnel or track) is tinted red already while drawing, and shines for a while after letting go.

## [0.11.2] – 2026-11-16

Day and evening govern landscape light in 2D and 3D, lamps shine in the evening, and control appearance is in the ☰ menu.

- Control appearance (Auto / Light / Dark) is a new row in the ☰ menu and changes only buttons and panels. Landscape light in 2D and 3D is determined solely by Day/Evening, so a dark device no longer draws night by day.
- Lamps in 2D shine clearly in the evening and flood surroundings with warm light.
- Music does not quieten by itself at evening or with a dark appearance.

## [0.11.1] – 2026-11-16

Roads join exactly, and hidden small loops and overlapping sections unify by themselves.

- Road drawing and cars use the same exact joins. An older layout unifies by itself on loading; no repair tool is needed.

## [0.11.0] – 2026-11-15

A little garden with two trees and beds, lamps along paths, rounded figures and continuous roads in 3D.

- In Buildings is a garden with a low fence, fruit trees, two beds, a bench, a barrel and a watering can. It can be carried, turned and deleted; Undo/Redo and saving work. Plants change colours with the season and in winter snow covers the garden. Watering and harvesting are coming.
- In Buildings are lamps: place them singly or by dragging in regular rows along roads and tracks. In the evening they light surroundings and passing vehicles, and in winter they have a snowy cap. They can be carried, turned, deleted and brought back with Undo/Redo; placement is saved.
- Lamps on the map have a finer look from above and a gentler glow, so they do not cover the layout. They are comfortable to choose even zoomed out.
- Turning in a car and bus cab is smoother: the camera starts turning into the bend a moment earlier and smoothly aligns with the vehicle, instead of jerking sharply.
- Depot gates in 3D slide aside correctly when a locomotive arrives and departs.
- A person and rabbit have a rounder look in 3D up close and a simpler silhouette at a distance. Colours and transport stay the same.
- Figures at a station stand on the platform and do not sink into it; a platform in 3D matches its size on the map.
- Roads in 3D no longer have gaps in bends through which the landscape showed from the cab. Centre road markings are continuous too.
- An almost joined road end joins correctly to a junction. Cars can safely extricate themselves also from such a mutual block in an older saved world.

## [0.10.0] – 2026-11-15

A bus turning loop, a children's playground with slide and swing, and a smoother camera behind a vehicle.

- In the Roads menu is a green bus turning loop for a loose end of a road. A bus smoothly goes round a tree, stops by the passenger shelter, and returns in the opposite lane. A turning loop works in 2D and 3D, has snow in winter, and its tree changes with the season.
- An empty turning loop can be carried and removed; an occupied one waits until its vehicle leaves. Its placement and passengers are saved, and can be brought back with Undo/Redo.
- A refused drop of an occupied car park or depot no longer blocks the next touch.
- Waiting passengers on a turning loop do not overlap in 2D with a bus or each other.
- In Buildings is a playground with two little towers, a footbridge, a slide and a swing. Take passengers there on a trip, let them slide or rock them. It works in 2D and 3D and changes with the season.
- A playground can be carried also with its figures, turned and brought back with Undo/Redo. When deleted, passengers stay on the ground; on loading they continue a slide in progress.
- A playground has smaller towers, swing, slide and steps; bench and trees better match other landscape objects.
- The camera from behind a vehicle in 3D turns more smoothly in bends and on ramps, and does not jump.
- Woods in 3D form more natural irregular groves with finer shades. Daylight has milder contrast between sun and shade.

## [0.9.4] – 2026-11-14

Quick 2D and 3D buttons, big switching between bird's-eye view and cab, and deleting a switch with the eraser.

- At the top are two quick buttons, **2D** and **3D**; the highlighted one shows where you are now. The 3D button opens the last used 3D view.
- At the bottom in 3D, large buttons switch between the bird's-eye view and the cab; other buttons at the bottom are bigger too.
- A switch is flipped by tapping anywhere on its gold route, and on the rail it will flip to. With the Eraser, tapping it deletes only the switch; rails stay.
- Buttons that belong together are together, separated from others by a bigger gap: at the top view, pause and settings; at the bottom Hand, tools and Undo/Redo; in 3D vehicle and its controls.

## [0.9.3] – 2026-11-13

The camera above a vehicle follows bridge ramps better, and after returning the game finds new versions faster.

- After returning to the game a new version is checked even without waiting six hours. Quickly switching windows does not repeat the check, and no automatic dialogs disturb play.
- The camera from behind a vehicle keeps the same distance and turn also climbing and descending over a bridge, and aims more at the road ahead of the vehicle.

## [0.9.2] – 2026-11-13

A parent can turn on sending finished worlds (encrypted), and For parents buttons are protected by holding.

- In the For parents section of the ☰ menu, World sharing was added: once on, a finished world is sent in the background to a parent's private storage before a new one is created. A world is encrypted with a public key before sending, so only a parent can read it; only the world, game version and a random device number are sent.
- For parents buttons (Updates, Error reports, World sharing) react only after a longer hold, so a child does not switch them by accident.

## [0.9.1] – 2026-11-13

A camera from behind a vehicle, turning vehicles around, and a clearer ☰ menu split into three rows.

- The ☰ menu is split into three rows: New world, Look and performance, and For parents (Updates, Error reports).
- The cab's bottom bar gained two buttons: the view from behind the vehicle (third person, remembered) and turning a vehicle round. A train heads the opposite way; a car turns into the oncoming lane if free there.

## [0.9.0] – 2026-11-13

A car park, depot, passengers in cars and rocks bring your own layout to life in 2D and 3D.

- A car park with three bays, a hedge and flowers is in the Roads menu. Carry cars onto it with Hand; a whole car park can be moved with them.
- A depot in Buildings has opening gates. A set drives in and vanishes inside; tapping sends it out again. A train waits before closed gates.
- Into a standing passenger car, even a parked one, you can sit up to two passengers or animals. In 3D they are visible up close through transparent windows.
- Rocks in Nature alternate in three shapes. Carry, turn and remove them like houses; in winter they have snow, and in 3D simplify at a distance. While building they make way for tracks, roads, water and buildings.
- New objects and their contents are saved, and Undo/Redo works. Forest trees in 3D no longer grow into car-park bays.
- In a very dense layout cabs and fog may slow down in places on weaker tablets; automatic resolution reduction still helps.

## [0.8.1] – 2026-11-13

More detailed cars, freight wagons and broadleaf trees in 3D are available on all platforms.

- New models with fine textures and three levels of detail are now also used by PC, phone and other tablets. Automatic resolution reduction still helps under load.

## [0.8.0] – 2026-11-13

Setting off and stopping vehicles in 3D, fixed barriers, and more picturesque models and shadows on a Galaxy Tab A7.

- A triangle beside a vehicle picture sets off the chosen train, car or bus; a little square stops it. It works in the cab and from above; other traffic continues.
- Barriers in 2D and 3D run parallel to tracks also at diagonal level crossings. Cars and buses stop before them with their whole body.
- On a Galaxy Tab A7 cars, freight wagons and broadleaf trees have rounder shapes and fine textures up close. At a distance they simplify in three levels; they keep their colours, real cargo and seasons.
- Houses and trees on a Galaxy Tab A7 have shadows pre-drawn on the ground, stretched in the evening and gentler in overcast weather.
- The first preparation of a more detailed landscape on an A7 takes longer. Dense fog may still slow down in places even with automatic resolution reduction; its further tuning continues.

## [0.7.3] – 2026-11-12

More varied houses, smoother entry into 3D, spatial snow, cab selection and more varied woods in 2D.

- Houses have several colour variants of walls and roofs (the same in 2D and 3D, by place), so neighbouring houses are not all the same.
- In 3D houses and stations have a gently darker bottom of walls and a shadow under the roof edge, so they feel more grounded and painted.
- On entering 3D after editing a layout the game no longer freezes for a quarter of a second: landscape preparation spreads over several frames under the message "Preparing the 3D landscape…".
- Repeated entry into 3D after editing a layout is faster: only the landscape in places where something changed is recalculated.
- When slowing down, 3D lowers its resolution by itself; it returns sharpness more cautiously, only once it has a performance reserve also for a more detailed picture.
- In 3D snow falls in space, so flakes correctly respond to driving and looking around from the cab.
- Cab-to-cab switching among cars, buses and trains is possible directly while driving, via vehicle pictures in their colours.
- A swallow button returns the forward view in the cab.
- A target in the 3D bird's-eye view aims at the built layout without switching to the map.
- Woods in 2D have conifers and bushes among broadleaf trees too, with flowers in spring and snow in winter.
- Moving vehicles are easier to choose from above: a short tap opens the cab of the car your finger landed on, even if it creeps on meanwhile.

## [0.7.2] – 2026-11-12

Switching from a followed wagon to a locomotive cab no longer triggers a needless error report.

## [0.7.1] – 2026-11-12

Sharper 3D on tablet and phone, more moulded trees and shadows on a tablet, grass also when zoomed in.

- On weaker tablets trees and houses in the 3D bird's-eye view have a shadow stretched away from the sun, even though a real shadow is drawn only in the cab.
- In a zoomed-in 3D bird's-eye view grass and flowers are visible around the place you look at; from far they stay hidden.
- Tree crowns and conifers have a darker bottom and lighter top, so they feel more moulded.
- On a Galaxy Tab A7 and Moto G73, 3D in a wide bird's-eye view and in a locomotive cab is sharper (on the phone at full display resolution) when the camera does not move; while dragging and zooming the picture softens for a moment to stay smooth.

## [0.7.0] – 2026-11-12

A more beautiful and sharper 3D landscape with sky, trees and water, smooth also on a tablet.

- A new game picture with a wooden little train and a light sky.
- The 3D landscape has balanced light: grass and roofs do not overexpose, sunny sides are warm and shadows cool.
- Meadow, wood and field have richer colours in 3D, distinct from each other.
- The 3D landscape has a colourful sky by time of day and weather, and distant land softly vanishes into the horizon, with no sharp edge.
- Trees and houses have a darker place under them, so they stand better on the ground.
- In 3D woods grow broadleaf trees, conifers in groups and bushes; they flower in spring and change colour in autumn.
- A meadow has tufts of grass, flowers and soft patches; the layout of tufts and flowers matches the map.
- Water in 3D has a sandy bank, a light shallows and a darker, gently shiny deep; embankments are richer.
- In 3D fields have wooden fences and hedges.
- Houses have drawn roof tiles and wood, and ballast is visible under tracks. Distant tufts and flowers withdraw so the picture stays smooth.
- On weaker tablets 3D stays smooth: shadows are not drawn in the 3D bird's-eye view, but are in the cab and while driving a car; trunks and bushes cast no shadow.
- Fix: after turning off "3D shadows" the whole 3D scene no longer turns black.
- The 3D picture is sharper: on a PC it is drawn in window pixels, and on a verified phone with PowerVR BXM-8-256 graphics at a higher resolution than before. On a PC 3D edges are smoothed (MSAA 2×).

## [0.6.4] – 2026-11-11

A more stable 3D view with shadows on on some phones.

- On affected phones shadows adapt automatically so the game does not crash when entering 3D or zooming.
- If you turned shadows off, you can turn them on again in the game menu.

## [0.6.3] – 2026-11-11

3D shadows can be turned off in the menu, and the choice stays saved.

- The "3D shadows: on/off" switch works on the map and while viewing the landscape and cab. With 3D trouble, shadows can be turned off before opening it.

## [0.6.2] – 2026-11-11

Voluntary error reports help fix the game.

- In the game menu you can allow sending technical data about errors and crashes; a saved layout and pictures are not attached.

## [0.6.1] – 2026-11-10

Fixed installing updates directly from the game on Windows.

- A downloaded update now opens correctly in the installer on Windows, also from paths with spaces and diacritics.
- When moving from an older version on Windows, download the MSI from the release page and run it by hand. The original game need not be uninstalled.

## [0.6.0] – 2026-11-10

An optional 3D view, riding in vehicles, and smoother big layouts.

- The View button switches map, 3D landscape and the cab of a train, car or bus. The game starts on the map, where building continues; traffic is shared by all views.
- Tapping a vehicle or attached wagon in 3D opens its cab. Dragging looks around; a Forward button returns the view ahead.
- The 3D landscape shows woods, fields, water, little houses and stations, passable bridges and tunnels. It respects season, evening, rain, snow and fog.
- A prepared 3D landscape is reused on repeated switching; first preparation is about twice as fast, and during it the game shows information about preparation.
- A smoother view of a whole big layout when zoomed out, more economical car spacing checks, and fixed slowing of evening 3D.
- Smoother panning, zooming and turning of the 3D landscape with shadows and model details preserved.

## [0.5.2] – 2026-11-10

Smoother car traffic in a big layout, and the Save battery choice in the ☰ menu.

- Cars drive more smoothly also in a big layout with many vehicles.
- In the ☰ menu you can turn on Save battery: the game runs at a steady 30 frames, a tablet heats less, and movement is more even.

## [0.5.1] – 2026-11-10

Markedly smoother play in big layouts with many trains and cars.

- Smoother play in big layouts with many trains, cars, crossings, roads and houses.

## [0.5.0] – 2026-11-08

A music panel with volume, snow-covered stations, bridges over roads, and Windows updates via MSI.

- A following eye appears above Hand, outside the chosen train or car.
- Selection and eye hide after five seconds. Active following continues; another touch restores selection.
- A little house selection with its turning control also vanishes after five seconds; carrying, turning or holding the eye keeps it.
- When a tablet sleeps or is backgrounded, game and music pause. First touch or click resumes play. On Windows play continues when switching to another window.
- Windows updates download and launch straight from the game via the MSI installer; before installing, the layout saves and the game closes.
- Stations of both sizes have snow-covered roofs in winter. Snow was added also to bridge railings and tunnel edges.
- A bridge can be stretched along a track and prolonged beyond its ends. Cars pass under it also without a river; old bridges with a stream keep it.
- Bridge or Crossing tool: tapping a building rebuilds it as the other variant. Over water no crossing arises.
- In Hand a tunnel can be prolonged also with a train inside. Zoomed out, the nearer mouth is chosen; a touch cannot take a hidden train or passengers. On release, its new length and shape stay visible.
- At silence, music has a top crossed-out-note button offering track name and number, saved volume, mute and next track; the panel hides after a while.
- Tracks alternate after one playing, smoothly and with no repeat of the same track in a row. The game starts with a randomly chosen track.
- After longer mutual waiting at a junction, cars safely yield to each other and clear short connecting sections.
- A new big station has two crates side by side, a third on top in the middle, and two passengers opposite; a small stop two crates and one passenger. The top pile crate is taken first.

## [0.4.0] – 2026-11-08

Buses, weather, building under vehicles, and carrying and deleting whole trains.

- The Roads menu gained buses and stops with waiting passengers.
- A bus at a stop on its side waits 10 seconds and departs by itself; tapping its front sends it off earlier.
- Up to two people or animals fit into a standing bus. They can be set down by hand, carried into a train, and everything brought back with Undo.
- A stop and an occupied bus can be moved and carried to the bin; the world remembers them also after a new launch.
- In the Weather menu you choose weather independently of season and time of day. Rain, snow and light fog arrive smoothly and do not affect driving.
- Pause stops weather movement; the choice is saved, and Undo and Redo work for it.
- Tracks can also be built under a train or car. Dragging with the Track tool no longer grabs a vehicle or cargo in a train instead of building.
- A grabbed object is accompanied by a fine outline, round a whole train set. An invalid place differs in colour; Escape cancels carrying.
- In Hand you can lift a whole train by its locomotive and lay it also on a separate track. The preview checks room for all wagons and preserves cargo and passengers.
- A whole set can be carried to the bin and brought back with Undo. Invalid laying or cancelling a move restores the original position, driving and waiting at a station.
- During pause the game allows the display to sleep automatically by tablet settings. Resuming play keeps it on again.

## [0.3.0] – 2026-11-08

A clear top bar with pause and updates, and more reliable building and saving of a layout.

- Editing and deleting tracks at switches can no longer leave a layout that cannot be saved.
- Road branches reliably join also after further edits to surrounding roads.
- Undo and Redo after joining tracks preserve the original joining of switches.
- Escape cancels a drawn track, branch, repair and erasing; a following release then changes nothing.
- A new Pause button at the top stops trains, cars and countdowns at stations. Building and moving the view can continue; ▶ resumes driving.
- Top buttons are clear separate pictures: pause, aiming at the layout, and the ☰ menu.
- The game checks for updates also during longer play, at most once every six hours. An orange dot on ☰ warns of a new version; on Windows the menu opens its release with the installer.
- When laying a train, car and passenger, the future place is visible before letting go. The preview responds to traffic also with a still finger, and can be cancelled with Escape. An occupied place or missing track shows a picture response directly in the landscape.
- Tapping a vehicle no longer moves the camera by itself. Following is turned on by the eye picture at a chosen vehicle; holding a train is accompanied by a filling circle.
- While joining, the target track or road is highlighted. After inserting an object, Hand lights up briefly and shows return to play and panning.
- Drawing roads in a layout being built responds more briskly on repeated preview edits.

## [0.2.2] – 2026-11-08

A smoother layout, faster bridges and building, and more reliable traffic at crossings and switches.

- Cars give way to trains at crossings. Trains no longer brake for cars on a neighbouring road or cars left after deleting a road.
- A car at a crossing completes it also after tapping to stop. A local safeguard lets it leave before a train arrives; waiting before an occupied exit and a group of nearby crossings is preserved.
- Several trains passing switches at once no longer cause a long freeze of the game.
- A bigger layout with cars, trains, tunnels and bridges is drawn more smoothly, including driving and panning the picture.
- While moving a wood and fields, surroundings prepare gradually. A small building no longer needlessly renews decorations in the whole landscape.
- Loading a bigger layout and returning edits no longer repeats the same renewal of networks; fields prepare faster.
- The preview while drawing roads and streams responds more briskly, including bridges and crossings in progress.

## [0.2.1] – 2026-11-08

Smoother traffic in a bigger layout, background saving, and an installer for Windows.

- Trains and cars evaluate traffic faster; distant vehicles no longer burden checks at each track.
- Ongoing saving runs in the background. Before sleeping, closing or updating, the last finished edit is safely written out.
- Saving is less frequent: changes merge after 2 s of quiet, at most once every 10 s; movement and view are captured after about 30 s. An unchanged standing layout is not saved needlessly.
- Windows has an MSI installer: the game appears in the Start menu, a new version replaces an older one, and a saved layout stays also after uninstalling.

## [0.2.0] – 2026-11-07

Vláčky newly for Windows too, more comfortable roads, Hand mode, and a smoother layout.

- Newly downloadable also for Windows 10/11 (64-bit): just unzip the ZIP and run Vlacky.exe.
- Dead ends of roads have a circle while drawing and pull the drag. Joined roads smoothly prolong or join into a loop.
- Roads form one layer: a drag over a finished road surface does not double it; a branching and short joins form passable T and X junctions. Nearby junctions join into one.
- A closed drag uses finished sections, and a loop stays exactly joined. Tight overlaps and small tangled loops will not be built.
- A yellow mark in the preview shows a join; red warns of a tight bend, overlap or obstacle.
- New Hand mode: first button on the left. One finger moves the world and plays with objects; nothing is built or deleted by accident. The game starts in it, and returns to it after inserting an object.
- Tapping a train or car in Hand starts following it with the camera. Cinema (a second tap on Hand) hides the bar, and the camera calmly alternates moving vehicles.
- While carrying objects including a car to the bin, the camera stays in place. Manual zoom and return to the layout also end vehicle following.
- A layout with more tunnels and switches is smoother, especially on a tablet.

## [0.1.0] – 2026-11-07

First release for Android, with updates directly in the game.

- Drawing tracks with switches, bridges, tunnels, eraser and repair; trains, wagons, stations, cargo and passengers.
- Roads with junctions, level crossings and bridges; passenger cars drive on the right and wait for trains.
- Generated landscape with woods, fields, lakes and streams; painting the landscape, little houses, seasons, evening and music.
- New world → Updates finds a new version, downloads it, verifies it, and saves the layout before installing.
