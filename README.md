# 1 Billion Beers Please

![The title screen](docs/readme/title.png)

A first-person house party in PS1 style. 320x240 pixels, wobbly polygons, a DJ in the attic, a bar on the balcony, and you in the middle of it, holding the only kitchen key and a phone that will not stop buzzing.

Your job: **keep the party alive** without getting it shut down. Or getting carried out of it.

![The house at night](docs/readme/house.png)

**Contents:** [A night](#a-night) · [Meters](#the-meters) · [The fun formula](#how-fun-is-calculated) · [Tasks](#tasks) · [Bar, shots, games and fights](#things-to-do) · [Flatmates](#the-flatmates) · [Guests](#the-guests) · [Rare events and secrets](#rare-events-and-secrets) · [Controls](#controls) · [Start the game](#how-to-start-it)

---

## A night

You start at the shot table with a queue of guests in front of you. After that the night runs by itself: guests dance, drink, smoke and pick quarrels, things break, and your flatmates write to you about it.

| | |
|---|---|
| ![The DJs in the attic](docs/readme/attic.png) | ![The phone with the house chat](docs/readme/phone.png) |
| The attic: home of the DJs | The phone: what needs doing, and who does it |

### Three difficulties

![The difficulty menu](docs/readme/menu_difficulty.png)

| | BABY | NORMAL | PRO |
|---|---|---|---|
| You win after | 10 minutes | 14 minutes | never, it goes on until you lose |
| New tasks | come 1.5x slower | as tuned | come faster and faster |
| Open tasks cost | 0.6x | 1x | 1.25x, growing over time |
| Special | a free flatmate sometimes takes a task unasked | | you must **stay drunk** |

<details>
<summary>PRO details (spoilers)</summary>

- Open tasks cost twice as much and come twice as often after 20 minutes, up to three times.
- You have to stay at 35 drunk or more. The rule starts once you have been that drunk, or after 150 seconds. Drop below and you have 30 seconds to get back up, or the night ends as WACK. A game or the shot shift in progress always leaves you the last 12 seconds.
- Above 55 drunk, every drink counts only half.
- A mandatory bar shift comes every 7 minutes, and guests walk up to you more often.
- Your longest night is saved per player name.

</details>

### How it ends

![The six ending screens](docs/readme/endings.png)

| Ending | Why |
|---|---|
| **SURVIVED** | You reached closing time (BABY and NORMAL) |
| **WACK**, **LAME** or **BOOOOORING** | Fun hit 0. One of the three words, never the same twice in a row |
| **WACK** | On PRO also: you sobered up |
| **BUSTED** | The police came and you said the wrong thing |
| **WASTED** | The ambulance had to come a second time |

You can also give up from the Esc menu. After an ending, the next morning's group chat tells you what you did.

![Survived](docs/readme/survived.gif)

---

## The meters

![The HUD during a good moment](docs/readme/hud.png)

Three meters sit bottom left, and two more are never shown as numbers.

| Meter | How you see it | Goes up with | Goes down with |
|---|---|---|---|
| **Fun** (0 to 100, starts at 60) | A boombox. It goes wild from 82 and burns near 0 | Music, winning games and fights, good talks, serving at the bar | Open tasks, dead music, rude answers, lost fights, blackouts, smoke indoors |
| **Danger** (0 to 100, starts at 10) | A grey head filling with red. It steams from half full | Loud music (above volume 5), open windows, some open tasks, shoving people, lost fights | Quiet time, calming the neighbours, winning a fight |
| **Drunk** (blackout at 110) | A liver filling with yellow. It gets queasy from 70 | Beer sip +4, long drink sip +5, cup +12, shot +14 (+9 for a shot at the door) | 0.07 per second |
| **Stress** (hidden) | The head bounces to the beat | Several tasks open at once, doing tasks yourself, texting, lost fights | Time, a cigarette, being drunk soothes it |
| **Aura** (hidden) | A golden glow on your arms. Or a stink | Winning, combos, close calls, smoking inside, doing tasks fast | Losing, bad talks, letting kids in, stress |

| | |
|---|---|
| ![A bad moment: red head, full liver, burning boombox](docs/readme/hud_bad.png) | ![Very drunk](docs/readme/drunk.png) |
| Things are going badly | 96 drunk. Good luck walking |

**Danger at 100 brings the police.** It stays at 100 until you have talked them out of it.

**Drunk** bends the screen, makes you sway and, from roughly 67, stumble when you stop hard. In table games even a perfect throw can miss. At 110 you black out, wake up somewhere else and ask where you are. That costs a big chunk of fun and aura, but you lose 60 drunk.

**Stress** makes your hands worse: green zones shrink (to 60% at worst), your hands react up to 0.09 seconds late, and you get less time to answer. Drunkenness cancels half a point of stress per point of drunk.

<details>
<summary>What aura really does (spoilers)</summary>

Aura runs from -100 to 100 and slowly drifts back to 0.

![Aura multiplier chart](docs/readme/chart_aura.svg)

- At 40 and above you are officially cool: most guests no longer start fights with you, and the police forgive one wrong answer.
- From 40 to 100, deadlines stretch up to 1.75x.
- Below 0 you have less time to answer and fights get likelier (up to 1.5x).
- Every point of stress you gain costs half a point of aura.
- The "+10000 AURA" pop-ups are complete nonsense on purpose. They only get bigger when the real change is bigger.

| Gains | | Losses | |
|---|---|---|---|
| Fight won | +25 | Fight lost | -18 |
| Game won | +15 | Blackout | -15 |
| Rage cage close call | +15 | Beer pong lost | -12 |
| Cigarette puff indoors | +9 | Underage guest let in | -12 |
| Beer pong combo | +6 | Angry talk | -10 |
| Underage turned away or sent home | +4 | Wrong answer in a talk | -6 |
| Right answer at the bar | +3 | Stacked in rage cage | -5 |
| Task done by you, instantly | up to +12 x task size | Refusing a friend, wrong bar answer | -4 |

</details>

---

## How fun is calculated

Every second the game does one subtraction: **music minus tasks**, both measured in "normal open tasks".

- **Music**: each of the two party rooms gives half. Volume 1 cancels 2 tasks, volume 3.2 cancels 4, volume 10 cancels 5. A room with a broken receiver counts **against** you.
- **Tasks**: every open task that drains fun counts its size. A fresh ticket counts half of it, a bright red one 1.5x.
- **Positive result**: fun rises (multiplied by your aura, and worth less in an emptying house).
- **Negative result**: fun falls (divided by your aura, and at half speed while you are stuck in a fight, a table game, the toilet or a shift).

Music creeps louder on its own: it starts at volume 1, reaches 3.2 after about 3 minutes and 10 after about 6.5. Great for fun, terrible for the neighbours.

**Example** (NORMAL, aura 0, full house): both rooms at volume 3.2 give a music value of 4. A puke ticket that is half way to red counts 1.4, a fresh "empties" ticket counts 0.35. That is 4 - 1.75 = 2.25 in your favour, about **+4.2 fun per minute**. Now the DJ receiver dies: one half of the music flips from +2 to -2, the result is -1.75, about **-5.5 fun per minute**.

Finishing a task only stops the bleeding. Fun comes from music and from the good stuff:

<details>
<summary>One-off fun, in fun points at aura 0 (spoilers)</summary>

| Event | Fun |
|---|---|
| Fight won / lost | +10.5 / -10.5 |
| Blackout | -10.5 |
| Ambulance | -7 (and a lot of danger) |
| Receiver blows up | -5.6 |
| Game won | +4.2 (half if nobody challenged you) |
| Friend gets the beer or cigarette | +3.5 |
| Great talk / okay talk / wrong answer | +2.8 / +1.4 / -2.1 |
| Friend refused, or kept waiting too long | -2.8 |
| Guest served at the bar | +0.6, rising with fast serves in a row to +2.8 |
| Right / wrong answer over the counter | +1.4 / -1.4 |
| Guest walks off unserved | -2.1 (and danger) |
| Nice guest let in / turned away at the door | +2.1 / -2.1 |
| Playing rage cage | about +3.7 per minute (half if nobody challenged you) |

</details>

**Low fun empties the house.** Below 40, groups start to walk out. At 20 only half the guests stay, at 5 just a tenth. Above 70, new people keep arriving. In an empty house, everything good counts as little as 40%.

---

## Tasks

A new one comes due every 18 to 40 seconds (longer on BABY). With fewer than two open the next one comes sooner, and no new one appears while eight are waiting. The ticket turns redder the longer you leave it.

| Task | What you do | Hurts | Red after | Who | Next-task chance |
|---|---|---|---|---|---|
| Clean up the puke | Key, kitchen, trash bag, scrub, bin | fun (big) | 150 s | you or a flatmate | 15.0% |
| Bar shift | Get behind the bar | fun | 150 s | see below | 14.0% |
| Bathroom blocked | Knock 3 to 5 times until the couple comes out | fun | 160 s | you or a flatmate | 13.1% |
| Unclog the bathroom | A toilet mini-game. Do not ask | fun (big) | 160 s | you or a flatmate | 9.3% |
| Restock the bar | Carry a beer crate and a bottle box up from the garage | fun | 150 s | you or a flatmate | 9.3% |
| Collect the empties | Pick up the bottles, take them to the crate | fun (small) | 200 s | you or a flatmate | 9.3% |
| Fill the hallway fridge | Crate from the garage into the fridge | fun (small) | 200 s | you or a flatmate | 9.3% |
| Shot shift | Judge the queue at the door | danger | 130 s | you or a flatmate | 9.3% |
| DJ set overheated | Swap in a fresh receiver from the garage | **the music** | 90 s | **only you** | 5.6% |
| Room 5 set overheated | Same, for the other room | **the music** | 90 s | **only you** | 5.6% |
| Neighbours at the door | Talk to them, turn it down, shut the windows | danger | 90 s | you or a flatmate | when a room hits volume 10 |
| Fresh air | Drag a passed-out guest outside | danger | 150 s | you or a flatmate | on its own timer |
| Play beer pong / rage cage | Win / play | nothing | | you | when you sit down |

![Chart of task chances](docs/readme/chart_tasks.svg)

<details>
<summary>The fine print on those chances (spoilers)</summary>

The percentages assume all ten random tasks are possible and have waited equally long. In a real night they shift:

- A task that has not come up for a while gets likelier (twice as likely after 80 seconds, three times after 160).
- Nobody pukes at a boring party: only from 50 fun.
- Restocking only appears when the bar is actually running low.
- A task that is already open cannot come again.
- Receivers overheat at most 5 times a night, both sets together.

</details>

**Do it yourself or send somebody?** Doing it yourself, quickly, earns aura but adds stress. Texting a flatmate costs a little stress, and an open task counts only 40% while somebody is on it.

| | |
|---|---|
| ![Carrying a crate](docs/readme/carry_crate.gif) | ![The ambulance in the driveway](docs/readme/ambulance.png) |
| Crate duty | What happens if "Fresh air" waits too long |

---

## Things to do

### The bar shift

![Behind the bar](docs/readme/bar_shift.png)

Sixty seconds behind the bar. Thought bubbles show what people want: beer from the crate, long drinks from the keg (pour it yourself). Fast serves build a streak. Some guests ask you a question while you hand over, and a right answer gets tips.

Once a night (on PRO again and again) a **mandatory shift** is announced. Only you can work it, you cannot leave, and while nobody is behind that bar it hurts as much as a dead receiver.

### The shot shift

![A guest's profile card at the shot table](docs/readme/shot_table.png)

Guests queue at the table and you get their profile card, dating app style. Swipe them in (and share a shot) or send them home. Read carefully: troublemakers hide behind nice photos. Stare for more than 25 seconds and they simply walk in.

Every shift also has at least one **underage** guest. Never a shot, never in. Sometimes the moustache is very convincing.

![An underage guest with a fake moustache](docs/readme/kid_card.png)

<details>
<summary>Card stats (spoilers)</summary>

- 80 different cards: 25 nice, 19 mixed, 21 trouble, 15 underage.
- The opening queue is 4 to 7 guests, later shifts 3 to 6.
- One underage guest per shift, never first in line. With four or more in line there is a 25% chance of a second.
- Letting a troublemaker or a child in raises danger. Turning a nice guest away costs fun. Turning away a hothead may start a fight.
- A flatmate judges adults right 80% of the time and catches underage guests 75% of the time.

</details>

![Taking a shot](docs/readme/shot.gif)

### Beer pong

![Beer pong](docs/readme/beer_pong.png)

Ten cups each, two balls a turn, both in means balls back. Aim with the mouse, hold, release in the green: **green sinks, yellow is a coin toss, red misses**.

- Every hit in a row makes the next one harder, and the ball starts to burn.
- From four in a row the rival gets sour (a little danger each time).
- After **six in a row** your throws turn into trick shots: the fadeaway and the lob. They only look and time differently.
- The computer players get tired of their own streaks, so there are no endless runs.

### Rage cage

![Rage cage](docs/readme/rage_cage.png)

Six players, two stacks of cups chasing each other. Sink yours and it moves left. Catch up with the other stack and that player drinks. Sink it first try and it jumps right onto their heels. If a stack is flying at you and you still hit: **CLOSE CALL**. Nobody wins, you get fun for every second.

### Talking

![A conversation](docs/readme/talk.png)

Every minute or so a guest grabs your arm. Friends want a beer or a cigarette (you have 90 seconds to deliver). Acquaintances quiz you with four answers against the clock. Some challenge you to a game, the drunk ones ramble forever, and the hotheads want trouble.

### Fights

![A fight in the garden against the Champion](docs/readme/fight.png)

Punch-Out in the back garden. Dodge, block (one second at most), punch body or head, watch your breath, and hit them early in a wind-up to earn a star for the uppercut. A fight lasts 90 seconds at most (135 against the Champion). If both are still standing, whoever fell less often wins, then whoever has more health left.

| Opponent | Falls until they stay down | Beware |
|---|---|---|
| The Lightweight | 1 | slow and polite |
| The Drunk | 1 or 2 | wild, irregular, sometimes misses alone |
| The Jabber | 2 | quick combinations |
| The Tank | 2 | guards a lot, hits like a wall |
| The Trickster | 2 or 3 | feints and holds the punch |
| **The Champion** | 4 | everything at once |

You can get up twice (mash the jump key). The third fall is final.

<details>
<summary>Fight chances and who shows up (spoilers)</summary>

Below 25 danger nobody starts a fight. From there the chance climbs in a straight line. After a fight there is peace for 3 minutes at zero danger down to 1 minute at full danger, and there is none while police or neighbours are around.

![Fight chance over danger](docs/readme/chart_fight.svg)

With 40 aura or more, only the most aggressive guests still try it.

![Opponent mix over danger](docs/readme/chart_foes.svg)

The Champion never shows up below 70 danger. At 100 he is nearly one in three. Very drunk guests are twice as likely to fight like The Drunk, and the most aggressive ones lean away from the two easy styles.

</details>

### Smoking, the toilet and other life skills

![Lighting a cigarette](docs/readme/smoking.gif)

A cigarette takes stress away. Smoking **inside** also gives aura, but every lit cigarette indoors, yours included, slowly drains fun. Tell indoor smokers to take it outside (most will be embarrassed, some will not).

---

## The flatmates

![The seven flatmates](docs/readme/flatmates.png)

Seven of them, all on the group chat, all sharing your one kitchen key. They drink as the night goes on. A tipsy one is slower. A drunk one is slower and **botches half of all jobs**. Errands sober them up a bit, and there are never more than three drunk at once.

| Flatmate | Known as | Botch chance when not drunk |
|---|---|---|
| Sophia | slow, never fails | 0% |
| Johannes | careful, by the book | 3% |
| Katharina | usually gets it done | 10% |
| Pia | reliable enough | 10% |
| Sophie | easily distracted | 15% |
| Juan | fast, drops things | 20% |
| Caro | quick, parties hard | 25% |

While one is carrying a crate for you, you can take it out of their hands and finish the job yourself.

---

## The guests

About a hundred people are at the party when it starts. The ones up close have their own minds: five traits from 1 to 5.

| Trait | What it changes |
|---|---|
| Chatty | how often they pick you to talk to |
| Party | how much they dance |
| Alcoholic | how fast they drink and get drunk. Very drunk ones may lie down for good |
| Aggressive | how many shoves it takes: never at 1, then 6, 4, 3 and 2 (fewer when danger is high) |
| Smoking | how often they need one |

Types you will meet: the Party animal, the Chain smoker, the Wallflower, the Drunk, the Brawler, the Socialite, the Raver and the Chill one.

Sprinting into a hothead counts as a shove. So watch where you run.

---

## Rare events and secrets

Stop reading here if you want to find them yourself.

<details>
<summary><b>The police</b></summary>

![The police arrive](docs/readme/police.png)

Danger at 100. A patrol car pulls up, the head meter blows its lid off, and two officers walk up to you. First visit: **2 of 3** answers right. Every later visit: **all 3**. 40+ aura forgives one. Get it wrong and you watch yourself being driven away.

</details>

<details>
<summary><b>The ambulance</b></summary>

A guest too drunk lies down. The first one can happen after 2 to 4 minutes, then every 4 to 6 minutes. Leave them for 100 seconds (longer with good aura) and paramedics carry them out: +35 danger, less fun. You get a warning 25 seconds before. **The second visit of a night ends it.**

</details>

<details>
<summary><b>The neighbours</b></summary>

Volume 10 fetches them. They wait 45 seconds at the door to be talked to, then give you 90 seconds to get down to 5 and shut the windows. A cheeky answer shortens that and raises danger. Their anger alone never calls the police, but the loud music will.

</details>

<details>
<summary><b>Children at the party</b></summary>

Let an underage guest in and everything that raises danger gets 25% worse per child, up to double. Find them and send them home. They have excuses ("I was only looking for the toilet."). After a minute the house chat starts to complain.

</details>

<details>
<summary><b>The Champion</b></summary>

Four falls to put him down, a longer fight, and only appears when the house is really up for it (danger 70 or more, 10% to 30% of fights).

</details>

<details>
<summary><b>The open kitchen</b></summary>

Leave the kitchen unlocked for more than 30 seconds and the guests raid it. Fun leaks until you lock it.

</details>

<details>
<summary><b>Smaller things to find</b></summary>

- Six sunk in a row in beer pong: trick shots.
- A rage cage close call.
- Ending screens have several designs and take turns.
- A new longest PRO night shows **NEW RECORD** on the ending screen.
- Walk out of a shot shift or black out during it, and the whole queue walks in unchecked.
- A blackout works in the middle of a drinking game too.
- A bar queue left waiting too long slowly drains fun and frays your nerves.

</details>

---

## Controls

All keys below except Esc and the mouse can be changed in Settings.

| Key | Action |
|---|---|
| W A S D | Walk. In fights: A / D dodge, S block, W + punch aims at the head |
| Mouse | Look and aim |
| Left click | Use, pick up, punch |
| Right click | Use what you are looking at, otherwise drink |
| Shift | Run |
| Space | Jump / action (star uppercut in fights) |
| Tab | Phone |
| E | Pockets |
| C | Drink (or puff, if you hold only a cigarette) |
| V | Smoke |
| P | Put down |
| Esc | Pause / give up |

## How to start it

1. Get **Godot 4.6.3**.
2. Open this folder's `project.godot` in Godot and press **F5**. Or from a terminal inside the folder:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

3. New here? Pick **Tutorial** in the main menu: an empty house where nothing can be lost. There is also an **Editor** to rearrange the furniture.

Want your own music? Drop `attic.ogg` and `room5.ogg` (or mp3, wav) into `music/`.

---

## Coming: co-op for 2 to 4 players

**In development, not playable yet.** The plan: one player hosts, friends join through a lobby, everybody keeps the same party alive together, each with their own drunkenness and nerves.
