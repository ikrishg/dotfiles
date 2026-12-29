#!/bin/bash
# Mission Control Spaces: pin apps to desktops by *index*, resolved at runtime.
# Space UUIDs are generated per-Mac, so nothing machine-specific is hardcoded:
# Desktop 1/2/3 UUIDs are read live from com.apple.spaces ordering (Main display).
# If fewer than 3 desktops exist, bindings are applied for the desktops that
# do exist and manual instructions are printed (spaces cannot be created
# programmatically on modern macOS). Idempotent: writes (and restarts
# the Dock) only when the current bindings differ from the desired ones.
# Dry-run/test hook: MAC_SPACES_PLIST=/path/to/fake.plist CHEZMOI_SPACES_DRYRUN=1
python3 - <<'PY'
import os, plistlib, subprocess, sys

DRYRUN = os.environ.get('CHEZMOI_SPACES_DRYRUN') == '1'
FAKE_PLIST = os.environ.get('MAC_SPACES_PLIST')

DESKTOPS = [
    # Desktop 1: comms + media
    # Brewfile: notion-calendar, outlook, discord, slack, whatsapp, zoom, spotify
    # Also system apps: FaceTime, Mail, Messages, Music, Photos, iPhone Mirroring
    ["com.apple.facetime", "com.apple.mail", "com.apple.mobilesms",
     "com.apple.music", "com.apple.photos", "com.apple.screencontinuity",
     "com.cron.electron", "com.hnc.discord", "com.microsoft.outlook",
     "com.spotify.client", "com.tinyspeck.slackmacgap",
     "net.whatsapp.whatsapp", "us.zoom.xos"],
    # Desktop 2: browser
    # Brewfile: aside. Also Safari.
    ["com.apple.safari", "at.studio.asidebrowser"],
    # Desktop 3: work / dev / AI / editing
    # Brewfile: ghostty, zed, rstudio, grok-build-app, grok-bot, claude,
    # claude-duet, figma, affinity, cavalry, cap, shottr, imageoptim,
    # word, excel, powerpoint. Also Claude Code URL Handler, Xcode,
    # Terminal, Edits.
    # Unbound on purpose: Tinycast, Caffeine (menu bar, all desktops).
    ["com.anthropic.claudefordesktop", "com.anthropic.aibo.macos",
     "com.anthropic.claude-code-url-handler", "com.todesktop.230313mzl4w4u92",
     "com.anysphere.sand", "dev.zed.zed", "com.apple.dt.xcode",
     "com.mitchellh.ghostty", "com.apple.terminal", "com.figma.desktop",
     "com.canva.affinity", "so.cap.desktop", "com.scenegroup.cavalry",
     "com.burbn.basel.mac", "net.pornel.imageoptim", "cc.ffitch.shottr",
     "com.microsoft.excel", "com.microsoft.word", "com.microsoft.powerpoint",
     "com.rstudio.desktop"],
]
WANT = 3

def read_spaces():
    if FAKE_PLIST:
        return plistlib.load(open(FAKE_PLIST, 'rb'))
    out = subprocess.run(['defaults', 'export', 'com.apple.spaces', '-'],
                         capture_output=True)
    if out.returncode == 0 and out.stdout:
        try:
            data = plistlib.loads(out.stdout)
            # cfprefsd can intermittently return an empty dict for this
            # domain while the plist file on disk is intact; only trust
            # the export when it actually contains the spaces config.
            if isinstance(data, dict) and 'SpacesDisplayConfiguration' in data:
                return data
        except Exception:
            pass
    return plistlib.load(open(os.path.expanduser(
        '~/Library/Preferences/com.apple.spaces.plist'), 'rb'))

def ordered_uuids(data):
    md = data.get('SpacesDisplayConfiguration', {}).get('Management Data', {})
    for entry in md.get('SpaceAssignments', {}).get('ManagedSpaceOrdering', []):
        if entry.get('ManagedDisplayID') == 'Main':
            return list(entry.get('ManagedSpaceIDs', []))
    mons = md.get('Monitors', [])
    if mons:
        return [s.get('uuid', '') for s in mons[0].get('Spaces', [])]
    return []

def main():
    data = read_spaces()
    uuids = ordered_uuids(data)
    if not uuids:
        print("mac-spaces: no desktops found in com.apple.spaces; "
              "refusing to write empty bindings.", file=sys.stderr)
        sys.exit(1)
    desired = {}
    for i in range(min(WANT, len(uuids))):
        for bid in DESKTOPS[i]:
            desired[bid] = uuids[i]
    missing = WANT - len(uuids)
    current = data.get('app-bindings', {}) or {}
    # normalise keys to lowercase (Dock stores them lowercased)
    current = {str(k).lower(): v for k, v in current.items()}
    desired = {k.lower(): v for k, v in desired.items()}

    for i in range(min(WANT, len(uuids))):
        print(f"Desktop {i+1}: uuid={uuids[i]!r} apps={len(DESKTOPS[i])}")
    if missing > 0:
        print(f"WARNING: only {len(uuids)} desktop(s) exist; bindings for "
              f"Desktop(s) {len(uuids)+1}..{WANT} skipped. To add desktops: "
              f"open Mission Control (F3), hover the thumbnails at the top, "
              f"click '+' {missing} time(s), then run `chezmoi apply` again "
              f"(this script is idempotent and self-heals).")
    if DRYRUN:
        print(f"DRY-RUN desired bindings ({len(desired)}): {desired}")
        print(f"DRY-RUN current bindings ({len(current)}): {current}")
        print("DRY-RUN match:", desired == current)
        return
    if desired == current:
        print("mac-spaces: already in sync, nothing to do.")
        return
    args = ['defaults', 'write', 'com.apple.spaces', 'app-bindings', '-dict']
    for k, v in sorted(desired.items()):
        args += [k, v]
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"mac-spaces: defaults write failed: {r.stderr.strip()}", file=sys.stderr)
        sys.exit(1)
    subprocess.run(['killall', 'Dock'], capture_output=True)
    print(f"mac-spaces: applied {len(desired)} app bindings, Dock restarted.")

main()
PY
