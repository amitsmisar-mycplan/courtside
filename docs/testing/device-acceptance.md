# Device acceptance (steps 6–8)

Device: founder's son's iPhone (confirmed 2026-10-07).

## First install — quick checks (~20 min)
- [ ] The home screen says **SnagPlay** under the icon; Settings lists it as SnagPlay; the camera, microphone and Photos
      prompts say SnagPlay; games and clips from before the rename are all still there ([0036](../decisions/0036-display-name-snagplay.md))
- [ ] App installs and opens; import a Camera-app video; mark, make clips, slow mo (does the log show the H.264 fallback?)
- [ ] Record Game: camera + microphone permission prompts appear once; preview is upright in both landscape directions
- [ ] Record 2 minutes on a table: tap 3 marks, Refocus, Undo one, wait 30 s for the screen to dim, tap while dim
- [ ] Hold-to-stop needs a full second; a quick tap on it doesn't stop
- [ ] Saved game has the right length; clips contain the tapped moments; clips are 60 fps (0.25× slow mo offered)
- [ ] Start recording, swipe the app away (force-quit), reopen → the recording comes back as a game with its marks
- [ ] Start recording, call the phone → recording stops, game is saved with an explanation

## Dimmed screen and Stop ([decision 0035](../decisions/0035-dim-wake-and-stop.md)) — on a tripod
- [ ] **Touch to wake:** let the screen dim (30 s without a touch), then touch it once. It wakes, and the flag count
      doesn't change
- [ ] **Wake plus quick tap:** let it dim, touch once, then again within about a second. One flag is added. Make
      clips: the clip is centered on the moment of the *first* touch
- [ ] **Recording state:** while dimmed, the red dot, the time and the flag count are readable from where you stand,
      and it doesn't look switched off
- [ ] **Setting off:** Settings → Recording → Dim screen while recording **off**. Record 2 minutes without touching:
      it never dims, and the phone never locks
- [ ] **Stop by tap:** one tap on Stop ends the recording. **Record Part 2** is the big button; tap it and record. The
      same game now has Part 1 and Part 2
- [ ] **VoiceOver on:** Stop reads "Stop recording". The dimmed screen reads "Recording, time, marks. Touch to wake."

## Recording flow fixes ([decision 0034](../decisions/0034-record-more-parts.md)) — on a tripod
- [ ] **Screen stays on:** record for 20 minutes without touching the phone. It never locks, and recording is still
      going at the end. (The app dims itself to near-black after 30 s idle, as before; that's not the lock.)
- [ ] **Wake-up touch:** after a long idle stretch, switch to another app and back, or lock with the side button and
      unlock. The first touch within a second of coming back adds no flag. Normal taps during play still flag
      instantly.
- [ ] **Record again:** Start, stop after a few seconds, then tap **Record Part 2** on the finished screen and record
      again. Done: one game with Part 1 and Part 2, and the flags from each recording are in their own part
- [ ] **From the game page:** Add Video → **Record Part N** on an imported game and on a recorded one. The new part
      shows in the same game
- [ ] **Auto-lock comes back:** after stopping and tapping Done, leave the phone on the games list. It locks at your
      usual auto-lock time. Same after the app was sent to the background mid-recording (recording stops and saves,
      as before)

## Recording lens ([decision 0026](../decisions/0026-ultra-wide-lens.md))
- [ ] First Record Game opens on 0.5× (highlighted); the preview shows about twice as much as 1×
- [ ] Tap 1× and back to 0.5×: the preview switches within a second, stays upright, and Start Recording works after
- [ ] On a tripod at the sideline, 0.5× shows the whole court; note how small players look
- [ ] Choose 1×, close the screen, force-quit, reopen Record Game → still 1×; set it back to 0.5×
- [ ] While recording, the 0.5× / 1× buttons are gone and the status box shows the lens; tapping marks still works
- [ ] Record 1 minute on each lens; save a clip of each to Photos (Original) and check its info: 1080p and 60 fps
      (if the 0.5× clip is 30 fps, note the phone model; the app falls back to 30 fps when a lens has no 1080p 60 fps)
- [ ] Refocus after switching: the picture sharpens and stays locked
- [ ] Save a 0.5× clip as Vertical with Tight (the 77 % limit on 1080p): are players big and sharp enough to share?

## Aim points ([decision 0028](../decisions/0028-aim-keyframes.md))
- [ ] Save a landscape clip as Vertical: the clip plays under the 9:16 window, one diamond at the start of the scrub bar;
      dragging aims the whole clip, as before
- [ ] Scrub to where the play moves, Add Aim Point, drag the window onto your player; add 1–2 more; Play: does the window
      glide calmly and arrive on each point? Does any glide feel too slow or fall short?
- [ ] Tap a diamond (jumps there, window yellow), drag it along the bar, Delete Aim Point
- [ ] Save Vertical with 3 points: in Photos, does the saved video move exactly like the preview? Note the save time
      next to a one-point save of the same clip
- [ ] Leave the sheet and come back, and force-quit and reopen: the points are still there
- [ ] Trim the clip shorter, then open Vertical again: points inside stay on their moments, outside ones sit at the edges
- [ ] With a slow-mo version showing: points land on the same moments, the glide through the slow part is slower
- [ ] Largest text size: video shrinks, controls stack, Save Vertical reachable by scrolling

## Clearer Slow Mo and Vertical screens
- [ ] Slow Mo: one play icon on the video and one Preview button; "your tap" under the yellow line; the line under the
      buttons says Save Slow Mo keeps it with the clip. The summary reads "Slow part: … Final video: … About …"
- [ ] Save Slow Mo → back on the clip, Slow Mo is selected and the note says to tap Save to Photos; it fades after a few
      seconds. In Photos, nothing new until you do
- [ ] Vertical: titled "Vertical Video"; outside the frame is clearly darker, "Only the bright part is kept." on the
      picture; the two numbered steps; Add Aim Point / Delete Aim Point; the zoom note names the limit
- [ ] VoiceOver: the video reads "Preview", the buttons read "Save Slow Mo", "Add Aim Point", "Delete Aim Point"; the
      slow-mo saved note is announced
- [ ] Largest text size on both screens: nothing cut off, the video keeps its size

## Framing presets ([decision 0032](../decisions/0032-framing-presets.md))
- [ ] Save a landscape clip as Vertical: Medium is selected, "Shows about 50% of the court width."
- [ ] Wide / Medium / Tight on a real play: which one keeps your player in frame without cutting the others off? Save
      one of each and compare in Photos
- [ ] With one aim point the side warning shows; add a second point and it goes away (except on Tight)
- [ ] Advanced: the slider still works; moving it deselects the choice; Save uses that zoom
- [ ] A 1080p clip (default clip quality): three choices, Tight is the 77 % limit. A clip from 720p footage: Wide and
      Medium only
- [ ] VoiceOver reads "Framing, Medium" and the readout; largest text size: nothing cut off

## Auto-follow ([decision 0033](../decisions/0033-auto-follow.md)) — at a real game, on a tripod if you can
- [ ] Film a few minutes from a tripod, make clips as usual, then Save to Photos → Vertical on 3 or 4 of them (one with
      the shot at the far basket on each side): Auto-follow is on, "Finding the action…" shows for a few seconds, then
      "Follows the action automatically." Note roughly how long it took for a 13 s clip
- [ ] Play each one in the preview: does the frame keep the shooter and the play around them? Save one and compare it in
      Photos with the same clip saved with Auto-follow off. **Write down how many were better, same, worse**
- [ ] The switch flips with a single tap (the Simulator needed a swipe; check a finger works)
- [ ] Drag the frame on one: the switch goes off and the points stay where they were, now yours to adjust
- [ ] Turn it off: the frame goes back to the middle; close and reopen Vertical: it's still off for that clip
- [ ] Wide / Medium / Tight with Auto-follow on: the frame still follows, wider or tighter
- [ ] Do the same on a clip from a recorded game and an imported one: both behave the same
- [ ] After a dozen clips, does the phone feel warm, or is the battery noticeably lower than usual?
- [ ] Delete a clip you used: nothing else changes (its saved scan goes with it)

## Find Moments ([decision 0029](../decisions/0029-find-moments.md))
- [ ] Import a full game you didn't mark (60–90 min), open it, Find Moments: the progress bar moves and the time it
      took is reasonable. **Note the minutes of video and how long it took** (the Simulator does about 0.3 s per minute;
      the phone hasn't been measured)
- [ ] Mid-scan, press Stop, then Find Moments again: it picks up near where it stopped, not from 0:00
- [ ] Mid-scan, switch to another app for a minute and come back: it carries on (or says Paused, then carries on)
- [ ] Go through the list: does each one play the right stretch? How many are plays you'd have tapped, how many are
      the other team, timeouts, or nothing? Write the count down: it decides whether the threshold needs tuning
- [ ] Accept a few, Dismiss a few, Undo one of each; Done → clips are made as usual; the clips cover the plays
- [ ] Mark a few plays by hand first, then Find Moments on another game half: nothing is suggested within 13 s of them
- [ ] A game with two parts: the button opens a menu of parts; each part has its own list
- [ ] A game recorded in the app (not imported) works the same way
- [ ] Largest text size: rows stack, Accept / Dismiss stack full width, the video stays on top
- [ ] Review layout ([0031](../decisions/0031-moments-review-layout.md)): the preview fills about half the screen;
      Accept → the row says Added, fades out, the next one plays; Undo in the bar brings it back
- [ ] Tap the preview → full screen sideways; arrows step through; Accept / Dismiss there; the shrink button returns to
      the list upright. Turn the phone sideways from the list → full screen; upright → the list
- [ ] A game filmed with the phone upright: the preview shows the whole picture (not zoomed), full screen stays upright
- [ ] Scan Again (0029 amendment): on a part already scanned, with some accepted, some dismissed and some waiting,
      "⋯" → Scan Again → the confirmation; Cancel changes nothing. Scan Again → it listens from 0:00. When it finishes:
      the accepted ones and their marks and clips are still there, no dismissed moment is back (Show Reviewed), and the
      waiting list is new. **Note how long it took**
- [ ] Scan Again, then Stop part way: the list is exactly as it was; Scan Again again picks up where it stopped
- [ ] Scan Again, switch to another app for a minute and come back: it carries on, as the first scan does
- [ ] **Per-slice limit ([0039](../decisions/0039-find-moments-time-slices.md)) — the Edison game:** Scan Again on
      Northwood vs Edison. When it finishes, the waiting list has suggestions after 60:00 (before: none after 54:12),
      your 16 marks and clips are unchanged, and none of the 7 dismissed moments is back. Watch the late ones: are they
      plays? **Note the total** (at most 27; it was 23)
- [ ] Another long game (60+ min) never scanned: every 10 minutes with any crowd reaction has at least one suggestion

## Player tags ([decision 0030](../decisions/0030-player-tags.md))
- [ ] Open a clip: "Tag Player" sits beside the time line under the video; the video is the same size as before
- [ ] Tap it → Add Player… → name and number → the clip shows the name chip; tap again → pick another player or Untag
- [ ] Game page → Select → check several clips (in different parts, if the game has them) → Tag Player → pick one:
      every checked clip shows the chip
- [ ] Settings → Players → My Player → your kid; the game page shows All / My Player / Untagged / each other player;
      My Player shows only their clips, Untagged only untagged ones
- [ ] Close SnagPlay from the app switcher and reopen: the filter and My Player are as you left them
- [ ] Settings → a player → Delete Player: their clips stay (untagged), nothing else changes
- [ ] Largest text size: the Clip screen's tag moves under the time; rows show the tag (or "#7", or the dot); chips
      scroll sideways
- [ ] With Player banner on exports off (default), save or share a tagged clip: the video has no player name on it

## Organizer branding ([decision 0037](../decisions/0037-organizer-branding.md))
- [ ] **Organizer:** Settings → Exports → Organizers → Add Organizer. Name, tagline and website, a card color, and a real
      organizer logo from Photos (try a PNG with a transparent background) and one from Files. The preview shows the logo
      on the color. Save, then edit it and replace the logo; Cancel an edit after picking a logo: nothing changes
- [ ] **End card:** on a clip, Save to Photos → End card → the organizer → Vertical. In Photos the video runs 1.5 s
      longer and ends on the card: logo, name, tagline, website and "Made with SnagPlay", readable on the phone and not
      under Instagram's or TikTok's captions. The card is silent; the sound ends with the play
- [ ] **Remembered:** close and reopen Save to Photos (and after a force-quit): the organizer is still picked. End card
      SnagPlay → Original: the dark card with the orange name
- [ ] **The mark:** a small "SnagPlay" in the lower right of Original videos and lower left in Vertical, just above
      where the label sits. Readable but not distracting over a bright gym floor and a dark one. Post a Vertical to
      Instagram Reels and TikTok as drafts: the mark isn't under their buttons or captions
- [ ] **Share:** Share now shows "Making video with mark…" the first time (a few seconds), then instantly for the same
      clip. Settings → Exports → mark off: Share and Original Save are instant again with no label and no end card
- [ ] **Timing:** note how long Save to Photos takes with the mark on (Original and Vertical) for a 15 s clip, and with
      Export quality at Full quality on a 4K clip
- [ ] **Delete:** swipe an organizer away → confirm. Save to Photos then offers None / SnagPlay only, and a video saved
      earlier with its card still plays with it

## Highlight reels and recaps ([decision 0038](../decisions/0038-highlight-reel.md))
- [ ] **One game, 8 clips:** on a real game's clip list, Make Reel → Select All → Next. Drag two clips to new places,
      remove one, turn Slow mo on for a clip that has it. Length updates; above 60 s the warning shows but nothing blocks
- [ ] **9:16:** Save to Photos. Clips without a saved scan show "Finding the action… clip N of M" first. In Photos: title
      card, each clip following the play at Medium, hard cuts, the end card last, sound throughout. Note the time from
      tapping Save to "Saved" and how warm the phone gets
- [ ] **16:9:** the same reel as 16:9; portrait clips appear whole over a blurred fill. Post as a draft to YouTube or
      share to a Mac: it looks right full screen
- [ ] **Tournament recap:** with 2+ games that share a Tournament (one recorded, one imported if you have both), Make
      Recap → filter by the tournament → pick clips from both. The title defaults to the tournament; each clip carries
      its game's label; order is by game, then time
- [ ] **Music:** Sound → Add music from Files → a song you own. It plays quietly under the crowd noise and fades out at
      the end; a song shorter than the reel just stops. Close the screen, then Settings → General → iPhone Storage →
      SnagPlay: storage doesn't grow with each song
- [ ] **Cancel:** Cancel during a render → back to the editor with the clips as they were; nothing new in Photos
- [ ] **Long recap:** 20+ clips across 3 games, 9:16, Full quality on 4K footage. It finishes without the app being
      closed by the system; note the time
- [ ] **On the Mac:** the Mac build (below; "Designed for iPhone" is now off). Make Recap opens, clips can be picked
      with clicks, **drag-to-reorder works with click-and-drag** (and the remove buttons with a click), music can be
      picked from the Mac's files, and Save to Photos / Share work

## The Mac build ([decision 0040](../decisions/0040-mac-admin-app.md)) — on the founder's Mac, run from Xcode
In Xcode, pick the **Courtside** scheme and **My Mac** as the destination, then Run (⌘R). It signs to run locally, so no
account or team is needed. Its library (`maccatalyst.com.awave.courtside`) starts empty: games from the phone or from
earlier "Designed for iPhone" runs must be imported again.
- [ ] **Window:** it opens at a comfortable size (about 1150×770 on screen). Drag a corner smaller and larger: it stops
      at a minimum (about 690×460 since step 2) and the screens follow the window. Go into a game and back: the size you set stays.
      Quit and reopen: it opens at the comfortable size again
- [ ] **Nothing sideways or cut off:** the Games list, a game page, a clip, the marking screen and Find Moments all
      stay upright and fill the window. Close the marking screen: the Games list is still upright (the old bug)
- [ ] **Recording hidden:** no Record a Game on the empty list, no Record Game under Add Game, no Record Part N under
      Add Video, no Recording section in Settings
- [ ] **Import:** Add Game → Import from Files → a game video AirDropped from the phone. It's copied in (the original in
      Downloads is untouched) and plays. Import from Photos works too if the video is in the Mac's Photos
- [ ] **A clip still works:** mark 2 moments (click the mark button), Make Clips, play a clip, then Save to Photos and
      Share. The keep-or-delete question appears; choose **Keep**
- [ ] **Videos are not auto-deleted:** the game page shows no "kept until" date. On a game where you answered Delete
      instead, only that game's video goes. Optional, after a week: an older game's video is still there
- [ ] **Find Moments and a reel:** Find Moments on a long game finishes; Make Reel → Save to Photos works
- [ ] **Signing:** if macOS says the app is damaged or can't be opened, note the exact message (ad hoc signing is
      untested on your Mac)

## The Mac window, step 2 ([decision 0040](../decisions/0040-mac-admin-app.md)) — on the founder's Mac
Quit any running copy first, then Run from Xcode (My Mac). Use real games you don't mind marking; nothing here deletes a
video unless you choose Delete.
- [ ] **Layout:** games on the left (title, tournament and date, clips, length, size), a search box, Organizers, Make
      Recap, "X used · Y free" above the games, and "Drop videos here to import" at the bottom. Choose a game: its
      player, timeline, Moments panel, parts (if several) and clips appear on the right. Drag the window to its
      smallest: nothing important is cut off
- [ ] **Search:** type an opponent or tournament name: the list narrows; clear it: all games are back. While typing,
      M, Space, A and D only type letters (nothing marks or plays)
- [ ] **Drop one video** from Finder onto the sidebar: the drop zone highlights, then "Importing" with a percentage and
      Cancel; a new game appears and the original file is still in Finder
- [ ] **Drop several videos** at once: "Importing 1 of 3", "2 of 3"… one new game each. Drop a non-video file with
      them: it's skipped. Start another big drop and press Cancel: the import stops and nothing half-copied stays
- [ ] **Drop onto a game page:** "Drop to add as Part N" shows; after the copy the game has one more part, in order.
      The parts row switches the player between parts
- [ ] **File > Import Game… (⌘I):** the open panel allows several files; each becomes a new game. Add Video… on a game
      adds parts the same way
- [ ] **Mark with M:** play a game, press M at a good play: the player flashes, the Mark count goes up, a yellow tick
      appears on the timeline. Press M twice quickly: only one mark (2-second guard). Click Mark: another mark
- [ ] **Undo:** ⌘Z (or Edit > Undo Mark) removes the last mark; repeat. In the search box ⌘Z undoes typing instead
- [ ] **Shortcuts:** Space plays and pauses; ← / → jump 5 s; ⇧← / ⇧→ 1 s. If they don't respond after clicking a game
      in the sidebar, click the player once and try again (note which)
- [ ] **Make Clips:** after marking, "Make N Clips" appears above the clips; it makes them and the clips show with
      thumbnails; click one: the clip screen opens, Back returns to the game
- [ ] **Find Moments:** the button (and Game > Find Moments) starts listening with progress and Stop. When done, the
      panel lists moments; click one: the player jumps there and plays; A accepts, D dismisses the selected one; the
      row says Added or Dismissed, then fades and the next one plays. View > Show Reviewed brings them back with Undo;
      "…" > Scan Again asks first
- [ ] **Make Reel** (button and Game menu; disabled with no clips) and **Make Recap** (sidebar and File > New Recap)
      open the reel screens; a reel saves
- [ ] **Menus:** with no game selected, Undo Mark, Find Moments, Make Reel and Show Reviewed are grey; there's no
      Format menu and no New Window
- [ ] **Free space:** the numbers above the games and in the game header match Finder's "available" roughly, and go
      down after an import
- [ ] **Organizers** in the sidebar opens the organizer list; Edit on a game page opens opponent, score and notes
- [ ] **Delete:** right-click a game > Delete Game… asks first and frees its size

## Mac step 3: export to a folder ([decision 0041](../decisions/0041-mac-export-folder.md)) — on the founder's Mac
Quit any running copy first, then Run from Xcode (My Mac). Use a game with a few clips.
- [ ] **Choose the folder:** Export All… on a game (or File > Choose Export Folder…, or Settings > Export folder) says
      to choose the folder first. The picker opens in Movies > SnagPlay; click Open. Settings > Export folder now shows
      "~/Movies/SnagPlay". Quit and relaunch: it's still chosen (nothing asks again)
- [ ] **One clip:** open a clip, click Export to Folder (no Save to Photos or Share on the Mac). The sheet shows the
      folder, End card, and what's added. Export: progress, then "Exported 1 clip" with Show in Finder. Show in Finder
      opens the game's folder (it opens the folder; it doesn't select the file)
- [ ] **A slow-mo clip:** with its slow-mo version showing, Export Slow Mo to Folder: the file name ends "- Slow Mo"
- [ ] **Several clips:** Select in the clips area, tick three, "Export 3 Clips…": "Making clip 2 of 3…", then all three
      are in the game's folder. Right-click a clip > Export to Folder… exports just that one
- [ ] **A game's clips:** Export All… (and File > Export Clips… with nothing selected) exports every clip of the game
- [ ] **Files and names:** a folder named for the game and its date ("vs Huntington Beach High 2026-12-08"); clips
      named like "vs Huntington Beach High - Part 5 - 2.18 to 2.31"; they play in QuickTime
- [ ] **No overwrite:** export the same clip again: a second file "… 2.mov" appears; the first is untouched
- [ ] **Cancel:** start Export All… on a game with many clips and press Cancel after the first finishes: the files from
      this export and the new game folder are gone; nothing half-written is left (Finder: View > Show hidden files too)
- [ ] **Branding visible:** with the SnagPlay mark on and an organizer end card picked, the exported clip shows the mark
      in a corner and ends on the organizer's card; with Settings > Export quality at 1080p, a 4K clip comes out 1080p
- [ ] **Reel at 16:9:** Make Reel opens on 16:9. Export to Folder: "Exported to Folder", file named for the reel's
      title in the game's folder; Show in Finder opens it. The file is wide (court not cropped)
- [ ] **Recap at 16:9:** Make Recap, also on 16:9; exported at the top of the export folder, named for its title
- [ ] **Remembers 9:16:** pick 9:16 on a reel, close it, open Make Reel again: it opens on 9:16. Switch back to 16:9
- [ ] **Folder gone:** rename or delete the SnagPlay folder in Finder, then export: it says the folder can't be found
      and offers Choose Export Folder… (it doesn't fail silently). A renamed folder may simply be found again
- [ ] **Header:** the game's title, one stats line and the buttons (Find Moments, Make Reel, Add Video…, Edit) stay at
      the top while you scroll the page; nothing slides faded under the title bar; no faint "Games" beside the window
      controls. Narrow the window: the buttons become icons
- [ ] **Moments panel:** a white card with an edge, black text that wraps; nothing overlaps its text
- [ ] **Phone unchanged:** on the iPhone, a clip still has Save to Photos and Share, and a reel Save to Photos and Share.
      Make Reel opens on 16:9 there too (the one phone change)

## Mac step 4: Vertical in folder exports ([decision 0042](../decisions/0042-mac-vertical-folder-export.md)) — on the founder's Mac
Quit any running copy first, then Run from Xcode (My Mac). Use a game with a few landscape clips: at least one you aimed
on the phone (Vertical with aim points or auto-follow) and one you never exported as Vertical.
- [ ] **Format choice:** open a clip and click Export to Folder. The sheet shows Format: Original (16:9) / Vertical
      (9:16) / Both, starting on Original. The text below says which format and how many files ("Makes 1 file, 9:16…")
- [ ] **One clip as Vertical:** pick Vertical, Export. "Exported 1 file". In the game's folder: "… - Vertical.mov".
      Play it in QuickTime: tall (1080×1920 in Window > Show Movie Inspector), the play in frame
- [ ] **Remembered:** close the sheet and open Export on another clip: it opens on Vertical. Set it back as you like
- [ ] **A game's clips as Both:** Export All… with Both: the text says "Makes N files: an Original and a Vertical of each
      clip". Clips that were never scanned show "Finding the action… clip 1 of 3" first, then "Making file 2 of 6
      (Vertical)…". Each clip gets "Name.mov" and "Name - Vertical.mov"
- [ ] **No stored aim follows the play:** in the Vertical of a clip you never aimed, the frame moves with the action (it
      isn't stuck in the middle). Export it again: no "Finding the action" this time (the scan was saved)
- [ ] **Stored aim used:** a clip you aimed on the phone (points or auto-follow) comes out pointing where you aimed it
- [ ] **Branding:** with the SnagPlay mark on, the game label on and an organizer end card picked, the Vertical shows the
      label and the mark and ends on the organizer's card, as the phone's Vertical does
- [ ] **Portrait and slow-mo:** a portrait clip's Vertical fills the frame like the phone's; a clip showing its slow-mo
      version exports "… - Slow Mo - Vertical.mov", in slow motion
- [ ] **Files and names, no overwrite:** export the same clip as Vertical again: "… - Vertical 2.mov" appears; the first
      is untouched
- [ ] **Cancel:** start a Both export of several clips and Cancel during a Vertical: the files from this export are gone,
      and anything that was already in the folder stays
- [ ] **Phone unchanged:** on the iPhone, Save to Photos > Vertical still opens the framing editor and saves as before

## Mac step 5: Vertical zoom on wide-court footage ([decision 0043](../decisions/0043-vertical-zoom-wide-court.md)) — on the founder's Mac
- [ ] **Zoom row:** open File > Export Clips… on "vs Huntington Beach High" with Format at Vertical or Both: a Zoom row
      shows Wide / Medium / Tight with **Wide** picked; with Original the row is hidden
- [ ] **Part 3 at Wide:** play the Part 3 clip (1:15–1:28) with Slow Mo showing, then export just that clip as
      Vertical at Wide. Watch it beside the Original: the play stays in frame, notably 6–14 s, where Medium lost it
- [ ] **Part 3 at Medium:** export it again at Medium (it lands as "… - Vertical 2"); compare. Note whether at 9–13 s
      the play is right or left of the window (decision 0043 says the evaluation marks put the play to the right)
- [ ] **Remembered:** close the sheet and open it again: the zoom you picked last is still picked
- [ ] **A fast break:** export one fast-break clip at Wide; note any second where the ball handler leaves the frame
- [ ] **Reels unchanged:** a 9:16 reel still frames at Medium, as before

## Mac Slow Mo window — on the founder's Mac
- [ ] **Slow Mo window shows everything with no scrolling:** open a clip, tap Slow Mo. The poster, Speed, Slow part, the
      "Slow part: … Final video: …" line, Preview, Save Slow Mo and the "Saved with this clip…" note all show, and
      nothing scrolls
- [ ] **Short window:** make the main window much shorter (about 600 pt), open Slow Mo again. The sheet stays inside
      the window, and scrolling inside it reaches Save Slow Mo
- [ ] **iPhone unchanged:** on the phone the Slow Mo sheet looks exactly as before

## Background clip-making ([decision 0017](../decisions/0017-background-clip-resume.md))
- [ ] Import a long game (10+ min), tap 8+ marks, Done → "Making clip 1 of 8"
- [ ] After the first clip, switch to another app for 1 minute (use it; don't just lock the phone)
- [ ] Return → the screen said "Paused" or kept going, then "Finishing your clips" and it continues by itself
- [ ] Game page: one clip per mark, no duplicates, earlier clips play; the full game video is still there
- [ ] Start again on another game, switch apps, then swipe SnagPlay away in the app switcher; reopen → "Finishing your
      clips" opens by itself and makes only the missing clips
- [ ] Tap Stop mid-run, close and reopen the app → nothing resumes by itself; "Make N Clips" waits on the game page
- [ ] Slow Mo on the game's first clip (tap in the first 10 s): 0.5× is offered on 30 fps footage ([0018](../decisions/0018-frame-rate-from-frame-gaps.md))

## Acceptance test (spec) — do not skip #1

- [ ] 1. Record 90 continuous minutes on a tripod in a gym-sized room
- [ ] 2. Tap at least 20 marks spread across the full duration
- [ ] 3. No interruption, no thermal shutdown, >20% battery remaining from a 100% start
- [ ] 4. All 20 clips extract and contain the tapped moments
- [ ] 5. Force-quit mid-recording → partial game is recoverable
- [ ] 6. Phone call mid-recording → graceful stop and save

Also measure: clip export time per clip on this device ([open question 2](../status/open-questions.md)).


## Player lower-thirds ([0045](../decisions/0045-player-lower-thirds.md))

- [ ] Enable Settings → Exports → Player banner on exports. Export a tagged clip: name/jersey/color
      appear briefly at the start, fade out, and do not reappear at the close. Untagged clips show none.
- [ ] Review Original and Vertical, long names, no jersey number, short clips and slow-mo on real footage.
      Text stays readable and clear of game labels, watermark and platform captions/buttons.
- [ ] Save/Share on iPhone and Original/Vertical/Both folder exports on Mac agree.
- [ ] Export a reel with tagged and untagged clips: banners restart for each tagged segment only,
      never over title/end cards. Check the sound and slow-motion timing remain correct.
- [ ] Rename/recolor/retag a player, reopen export and repeat: the new banner replaces the cached one.
      Disable the setting or untag: the next export has no player banner.
- [ ] Review the setting on a small screen, with large text and VoiceOver; review the exported result
      on a physical iPhone and Mac. Existing source footage and clips remain unchanged.

## Direct vertical sharing — physical iPhone review pending (2026-12-21)

Use the reviewed `codex/iphone-vertical-sharing` build. These boxes are deliberately
unchecked; simulator and automated results do not establish phone acceptance.

- [ ] Open an existing landscape clip → Share → Vertical. Check the preview,
      Wide / Medium / Tight, aim controls and Share Vertical on a small screen.
- [ ] Share to an installed receiving app or AirDrop to your own Mac. Inspect the
      received file: 9:16 framing, complete duration, audible sound and correct
      orientation. Confirm actual receipt separately from closing the share sheet.
- [ ] With player banners enabled, verify the player name/number, label and mark
      remain readable; repeat with an end card.
- [ ] Show an existing slow-motion version and share Vertical; verify its slow
      segment is retained once. Repeat with a portrait clip and Original.
- [ ] Cancel during rendering and dismiss the system share sheet without sending;
      retry. Check that the clip, source, saved framing and game counts remain.
- [ ] Deny Photos access in iOS Settings: direct sharing still works. Separately
      check that Save to Photos retains its permission guidance.
- [ ] Increase text size and verify all primary actions remain reachable.


## Vertical reel framing — founder review pending (2026-12-21)

- [ ] On iPhone, Make Reel → choose clips → 9:16: Zoom starts Wide when no reel zoom has been saved.
- [ ] Choose Medium, close, then Make Recap → 9:16: Medium is remembered. Repeat with Tight.
- [ ] Switch 16:9: Zoom disappears and the whole clip is shown in the export. Return to 9:16: choice remains.
- [ ] Export the same short landscape reel at Wide, Medium and Tight; compare the visible court and confirm audio.
- [ ] Include portrait, lower-resolution and slow-motion clips; check orientation, safe zoom and timing.
- [ ] With a tagged player, verify the banner, game labels, opening title and end card in the rendered reel.
- [ ] Share on iPhone and save to Photos; inspect the received/saved video. Repeat via Mac Export to Folder.
- [ ] On a small screen and at larger text sizes, Zoom and export actions remain accessible.

No checkbox is completed by automated tests alone.


## Audio-first video ranking (0049) — pending, 2026-12-22

Follow [the review walkthrough](video-ranking-review.md). No checks below are complete.

- [ ] Existing games/suggestions survive installation and optional-field migration.
- [ ] Audio-only suggestions remain after video cancellation, background expiry or missing hoop.
- [ ] Positive video support changes review order only; no marks/clips are made automatically.
- [ ] Review order, selected preview, Accept/Dismiss/Undo and multipart timestamps agree.
- [ ] Upright/rotated footage, responsiveness, memory, heat and battery are acceptable on iPhone.
- [ ] Real-footage ranking is useful compared with audio-only results; no research precision
      figure is treated as end-to-end product accuracy.


## Saved reel drafts — review pending (2026-12-22)

- [ ] Make a reel, reorder clips, choose slow motion, title, 9:16 framing and an end card; Save Draft.
- [ ] Close, quit/relaunch, open Saved Reels and confirm the arrangement/options remain.
- [ ] Add music, save, close and reopen; export and listen for the selected music.
- [ ] Change a saved draft, Close → Discard Changes; reopen the earlier saved version.
- [ ] Close an unsaved reel → Cancel stays in the editor; Save Draft saves and closes.
- [ ] Using disposable test clips only, remove a referenced clip through the app; reopen and inspect the missing-clip notice.
- [ ] Delete a draft with confirmation; verify all clips and game videos remain.
- [ ] Repeat on Mac; check the list with no games, small-screen layout and larger text.

These checks remain separate from automated tests and agent-operated Simulator checks.


## Manual player freeze — pending (2026-12-22)

- [ ] On iPhone and Mac, choose a frame, place/resize a ring and preview; Save, reopen and Remove work.
- [ ] Cancel leaves any saved highlight unchanged; scrubbing requires placing the ring again.
- [ ] Confirm exactly one second is held and ringed, clip audio pauses and resumes in sync, and original footage is unchanged.
- [ ] Review Original/Vertical, portrait/rotated footage and each crop preset; the chosen player remains visible.
- [ ] Slow-motion exports freeze the chosen action for one output second; no extra stretched audio.
- [ ] Reels with opening/closing cards and music remain synchronized; music continues during the hold.
- [ ] Saved drafts preserve their highlight choices after a clip's highlight is changed or removed.
- [ ] With disposable clips, trim out the chosen frame and confirm omission notice; widen trim to restore it.
- [ ] Check large text, small screens, export time and memory on representative real footage.

No manual acceptance is inferred from automated tests or simulator operation.
