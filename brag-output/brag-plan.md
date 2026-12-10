# /brag plan: a notch with a pulse

**What it is:** A personalized Boring Notch for Mac that shows live heart rate from an Apple Watch or a Google Fitbit, next to your music and lyrics.
**Who it's for:** Mac people who want their notch to do something personal.
**What sets it apart:** The notch reacts to your own body, not just your apps.
**Share line:** My MacBook notch has a pulse now. Should I open source it?

**Angle:** A familiar black notch turns out to be alive.
**Hook:** A heartbeat running through the notch, with "My notch has a pulse."
**Punchline / ask:** "Should I open source it?"
**Tone:** default, leaning polished: dark, calm, and clean, then heating up with the heart rate.
**Identity:** The app's own black notch, SF Rounded, and its real blue-to-red heart rate scale.
**Reused from the source:** HeartStyle (colors and trace), NotchShape, NotchLight, HeartStoryView, HeartStoryGraph.

## Stand-ins (nothing real is shown)
- Heart rates, the day's graph, and the low and high are simulated.
- The song shown is Headliner by Navaan Sandhu & Haakam, with its real cover from the owner's Apple Music, as the owner asked. The lyric area shows placeholder text instead of the real words.
- "Mukund" is the owner's own name, as shown in the app.

## Music
96 BPM, A minor, one beat = 0.625s. The kick is a lub-dub heartbeat. Every cut lands on a beat. Two soft chimes as the devices appear.

## Storyboard (44 beats, 27.5s, 60 fps, silent; brag-with-sound.mp4 has the music)
| Time | Beats | Scene | On screen | Caption |
|---|---|---|---|---|
| 0.00-4.40 | 7 | MacBook | Lid shut, swings open, screen wakes, the island grows out of the notch with the song and lyric | Live heart rate, in the notch. |
| 4.40-8.75 | 7 | Close-up | Camera flies into the island: lyric lines change beside the live number, heartbeat line below | |
| 8.75-13.75 | 8 | Works with | Notch switches to Mukund + heartbeat, a watch and a band, a pulse runs from each into the notch on every beat | Works with Apple Watch and Google Fitbit. |
| 13.75-17.50 | 6 | Climb | 72 climbs to 128, huge faint number behind, color heats up | It heats up when my heart works harder. |
| 17.50-21.25 | 6 | Open | Notch springs open: cover, music, Today's heart graph draws | Today's low, high, and the whole day. |
| 21.25-23.75 | 4 | Music | Closed: title, lyric line, number, soft light | Music, lyrics, heartbeat. One island. |
| 23.75-27.50 | 6 | Ask | Heartbeat, Apple Watch and Google Fitbit chips | Should I open source it? / Built on the open-source Boring Notch |

The MacBook, wallpaper and dock are plain drawings (generic colored squares, no real app icons).
The watch and band are plain drawings, not product images or logos. The app itself still only pairs with a Fitbit; the Apple Watch line is in the video only.

Previous version: work/v1/
