---
name: xeno-report
description: Finds out whether a problem in a Godot project comes from xeno, and drafts a GitHub issue if it does. Use when a state, derived value, effect or list in a project with addons/xeno updates wrongly, twice or not at all, when xeno prints an error that its docs do not explain, or when the user finds xeno awkward or misses something in it.
---

# Report a problem with xeno

A good report is a script that fails. It takes a moment to run, so find out with it whose mistake it is before anyone writes an issue.

If something goes wrong, start at step 1. If xeno works but is awkward, go to [Awkward, not broken](#awkward-not-broken).

## 1. Look it up

Most surprises are rules. If one explains it, fix the game, tell the user which rule it was, and stop. Look in:

- "Rules" in [the xeno skill](https://github.com/RKPinata/xeno-gd/blob/main/skills/xeno/SKILL.md)
- [Errors and Limits](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/errors-and-limits.md), for the message, if there is one
- the page of [the guide](https://github.com/RKPinata/xeno-gd/tree/main/docs/guide) about the function, such as `effect.md` or `lists.md`

## 2. Set up two projects

The script will run on the xeno in the game and on the latest release, each in an empty project. Run this once, in the folder with `project.godot`. It only reads from the game:

```sh
t="$(mktemp -d)" && echo "$t"   # Later commands need this path.
mkdir -p "$t/installed/addons" && cp -r addons/xeno "$t/installed/addons/"
curl -fL -o "$t/xeno.zip" https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip
unzip -q "$t/xeno.zip" -d "$t/latest"
diff -rq "$t/installed/addons" "$t/latest/addons"
for v in installed latest; do
  touch "$t/$v/project.godot"
  godot --headless --path "$t/$v" --import
done
```

- **If `diff` prints nothing,** the game has the latest release. Both will give the same result.
- **The version** is in `addons/xeno/VERSION`. Without that file, it is 0.2.0 or 0.2.1 if `addons/xeno/x.gd` has `func effect`, and older if not.
- **An import may crash at its very end.** That is a bug in Godot and does no harm here.
- **If there is no `godot` command,** look for the program (on macOS, `/Applications/Godot.app/Contents/MacOS/Godot`).

## 3. Write a script that fails

Save the smallest script that shows the problem as `$t/repro.gd`. It prints `PASS` if xeno does what its docs say, and `FAIL` with what it got if not. **Issues are public, so use made-up names and nothing from the game.** This one shows a node that follows another:

```gdscript
extends SceneTree

class Player extends Node:
	var health := X.state(100)

class Bar extends Node:
	var player: Player
	var shown := []

	func _ready():
		X.effect(func(): shown.append(player.health.value))

func _initialize():
	var player := Player.new()
	var bar := Bar.new()
	bar.player = player
	root.add_child(player)
	root.add_child(bar)
	await process_frame
	player.health.value = 50
	print("PASS" if bar.shown == [100, 50] else "FAIL: expected [100, 50], got %s" % [bar.shown])
	quit()
```

Leave out the nodes if the problem shows without them. An effect without a node needs a scope: `var scope := X.scope(func(): X.effect(...))`, and `scope.stop()` before `quit()`.

Run it after each change:

```sh
for v in installed latest; do
  cp "$t/repro.gd" "$t/$v/" && echo "== $v"
  godot --headless --path "$t/$v" --quit-after 60 -s res://repro.gd
done
```

Without `--quit-after`, a script that stops at an error never ends. If it prints neither `PASS` nor `FAIL`:

- **Godot crashed, or a file in `addons/xeno` does not compile:** that counts as `FAIL`. xeno may not work in this version of Godot.
- **A function is not found on one version:** it was renamed or removed. [The changelog](https://github.com/RKPinata/xeno-gd/blob/main/CHANGELOG.md) has the new name. Use it in the copy for that version.
- **Anything else:** the script is wrong. Fix it first.

## 4. Decide

| Installed | Latest | What it means |
| --- | --- | --- |
| `PASS` | `PASS` | Not reproduced. Compare the script with the game: owners, the order of writes, nodes that are freed, writes inside an effect. After five tries, tell the user what you ruled out. No issue. |
| `FAIL` | `PASS` | Already fixed. Offer to update xeno, following the xeno skill. Name what the changelog lists under "Changed" and "Removed" since the installed version. No issue. |
| `FAIL` | `FAIL` | Check that the script expects what the docs promise. Then look in [the changelog](https://github.com/RKPinata/xeno-gd/blob/main/CHANGELOG.md): if it is under "Unreleased", or a version that is newer than the latest release, the next release fixes it, so there is no issue. Otherwise it is a bug. If the changelog says that a version you ran has fixed it, the issue should mention that. |
| `PASS` | `FAIL` | The latest release broke it. It is a bug. Say so in the issue, and advise against updating. |

Tell the user the result in a sentence or two, with a way around it in the game if there is one. **Before you suggest an update or a way around it, try it in a copy of the game.** The script only shows one problem, and the game may have another.

## 5. File it

1. Search the issues, closed ones too, with two or three words: `https://api.github.com/search/issues?q=repo:RKPinata/xeno-gd+is:issue+WORDS`. If it is there, offer to add the script as a comment instead.
2. Write a title that says what goes wrong, such as "An effect stops after it writes to the same state twice", and this text:

   ````md
   ### Script

   ```gdscript
   # All of repro.gd
   ```

   ### What happens, and what did you expect?

   (What it printed, what the docs promise with a link, and errors from the output)

   ### Godot version and system

   4.7.2 on Windows 11

   ### xeno version or commit

   0.2.0. The latest release, 0.3.0, fails too.
   ````

3. **Show the user the title and the whole text, and ask.** They can see best whether something from their game is in it.
4. Once they agree, save the text as `issue.md` and run `gh issue create --repo RKPinata/xeno-gd --title "..." --body-file issue.md`. Without `gh`, or if it is not signed in, give them a link that fills in the form, with every value URL-encoded. `script` is the code without the fence, and the others are the text under the headings above:

   ```text
   https://github.com/RKPinata/xeno-gd/issues/new?template=bug.yml&title=...&script=...&result=...&godot=...&xeno=...
   ```

Do not file a bug without a script that fails. The one exception is a problem that a script cannot show, because it only happens in the editor or in an exported game. Then describe the steps instead, and say why there is no script.

## Awkward, not broken

There is nothing to run here. What helps is the code:

1. Take the code that the user had to write, and rename everything in it that comes from the game.
2. Look in [the guide](https://github.com/RKPinata/xeno-gd/tree/main/docs/guide) for a better way that exists already. If there is one, show it and stop.
3. Write down the code that they wish they could write. Ask if you are not sure: this is their idea, not yours.
4. Continue with step 5. The title says what they are trying to do, the text has the headings "What are you trying to do?" and "What would you like instead?", and the link is `issues/new?template=feature.yml&title=...&problem=...&idea=...`.

## Check a fix

1. Get the xeno with the fix. Once it is released, that is the latest release. Before that, there are two ways:
   - If the title of the pull request contains `[release]`, its run of the workflow "Release" has it for every system: `gh run download RUN_ID --repo RKPinata/xeno-gd --name xeno --dir "$t/fix"`.
   - Otherwise, build it for this machine: `native/build.sh` in a checkout of the branch, which needs [Blood and Clang](https://github.com/RKPinata/xeno-gd/blob/main/CONTRIBUTING.md#set-up). Then copy its `addons/xeno` to `$t/fix/addons/`.
2. Import `$t/fix` and run `repro.gd` there, as in steps 2 and 3.
3. If it prints `PASS`, ask the user before you replace xeno in the game. The editor has to be closed for that. Then let them play the part that went wrong.
4. Offer to write the result as a comment on the issue.
