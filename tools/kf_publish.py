#!/usr/bin/env python3
"""Publish a game to KFLauncher from the command line. Made so an AI assistant can do it for you.

  pip install cryptography
  python kf_publish.py setup   --name "Sam" --repo sam/my-games        (once; prints your maker card)
  python kf_publish.py publish --name "Sock Wizard" --version 1.0 --folder ./build --exe SockWizard.exe \\
                               --line "Match the socks." --notes "First version" --cover cover.png --upload
  python kf_publish.py publish --name "Web Game" --version 1.0 --url https://example.com/game --upload
  python kf_publish.py picture --name "Sock Wizard" --cover new.png --upload     (changes only the picture)
  python kf_publish.py list

--push puts the files on a branch called kflauncher with plain git. Use it if you can push but can't make
releases, as in Claude Code on the web. The packed game can be up to 95 MB.
--upload uses the GitHub command-line tool (gh), signed in as the repo's owner. Without it, the files
are left in ./kf-upload for you to attach to a release by hand.
Your key is kept in ~/.kflauncher/maker-key.pem. Never commit it or share it.
"""
import argparse, base64, datetime, hashlib, json, os, re, shutil, subprocess, sys, tempfile, time, urllib.request, zipfile
from pathlib import Path
try:
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding, rsa
except ImportError: sys.exit("This needs one package: pip install cryptography")

HOME = Path(os.environ.get("KF_HOME", Path.home() / ".kflauncher")); KEY = HOME / "maker-key.pem"; PROFILE = HOME / "profile.json"
SKIP = {".git", ".vs", ".svn", "node_modules", "__pycache__"}; SECRET = {".pem", ".key", ".pfx", ".env"}; LIMIT = 2000 * 1024 * 1024; BRANCH = "kflauncher"; PUSH_LIMIT = 95 * 1024 * 1024

def die(t): sys.exit("Error: " + t)
def clean_id(s): return re.sub(r"[^a-z0-9-]", "", s.lower().replace(" ", "-"))[:48].removeprefix("-")
def load_key(p): return serialization.load_pem_private_key(Path(p).read_bytes(), None)
def public_pem(k): return k.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo).decode()
def seal(body, key, what):
    t = json.dumps(body, ensure_ascii=False)
    return json.dumps({"body": t, "sig": base64.b64encode(key.sign(f"grudge-{what}:{t}".encode(), padding.PKCS1v15(), hashes.SHA256())).decode()}, indent=2)
def unseal(text, pub, what):
    try:
        e = json.loads(text); pub.verify(base64.b64decode(e["sig"]), f"grudge-{what}:{e['body']}".encode(), padding.PKCS1v15(), hashes.SHA256()); return json.loads(e["body"])
    except Exception: return None
def profile():
    if not PROFILE.exists() or not KEY.exists(): die("run 'setup' first.")
    return json.loads(PROFILE.read_text(encoding="utf-8")), load_key(KEY)
def card(p, k): return "GRUDGE-MAKER:" + base64.b64encode(json.dumps({"name": p["name"], "repo": p["repo"], "key": public_pem(k)}).encode()).decode()
def live_feed(p, k):
    # the list can live on a release or on the kflauncher branch; the newer one counts
    env = os.environ.get("KF_FEED")
    urls = [env] if env else [f"https://github.com/{p['repo']}/releases/latest/download/games.json", f"https://raw.githubusercontent.com/{p['repo']}/{BRANCH}/games.json"]
    return max((read_feed(u, k) for u in urls), key=lambda f: int(f["seq"]))
def read_feed(url, k):
    try: text = urllib.request.urlopen(url, timeout=20).read().decode()
    except urllib.error.HTTPError as e:
        if e.code == 404: return {"seq": 0, "games": []}
        die(f"couldn't read your current list ({e}). Try again, so your other games aren't dropped.")
    except Exception as e: die(f"couldn't read your current list ({e}). Try again, so your other games aren't dropped.")
    f = unseal(text, k.public_key(), "feed")
    if f is None: die("the games.json in your repo was signed with a different key. Use the key you were approved with.")
    return f

def setup(a):
    if not re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9_.-]*/[A-Za-z0-9_-][A-Za-z0-9_.-]*", a.repo): die("the repo should look like your-name/my-games")
    if clean_id(a.name) in ("", "house"): die("pick a maker name with letters or numbers in it.")
    HOME.mkdir(parents=True, exist_ok=True)
    if a.key:
        load_key(a.key); shutil.copy(a.key, KEY)
    elif not KEY.exists():
        k = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        KEY.write_bytes(k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.TraditionalOpenSSL, serialization.NoEncryption())); os.chmod(KEY, 0o600)
    p = {"name": a.name[:24], "repo": a.repo}; PROFILE.write_text(json.dumps(p), encoding="utf-8")
    print("Your maker card. Send it to the launcher's owner once; it has nothing secret in it:\n\n" + card(p, load_key(KEY)) + f"\n\nBack up {KEY} somewhere private.")

def publish(a):
    p, k = profile(); gid = clean_id(a.name); ver = clean_id(a.version.replace(".", "-")); tag = f"{gid}-{ver}"
    if not gid or not ver: die("the game needs a name and a version.")
    f = live_feed(p, k); before = next((g for g in f["games"] if g["id"] == gid), {})
    if before.get("version") == a.version: die(f"version {a.version} is already published. Raise the version number.")
    out = Path("kf-upload") / tag; shutil.rmtree(out, ignore_errors=True); out.mkdir(parents=True)
    at = f"https://raw.githubusercontent.com/{p['repo']}/{BRANCH}/" if a.push else f"https://github.com/{p['repo']}/releases/download/{tag}/"; files = []
    g = {"id": gid, "name": a.name[:40], "line": (a.line or before.get("line", ""))[:200], "version": a.version[:24], "players": (a.players or before.get("players", ""))[:12], "notes": (a.notes or "")[:1200], "date": datetime.date.today().isoformat()}
    if a.url:
        if not a.url.startswith("https://"): die("the web address needs to start with https://")
        g |= {"kind": "web", "url": a.url}
    else:
        if not a.folder or not a.exe: die("give --folder and --exe for a Windows game, or --url for a web game.")
        root = Path(a.folder); exe = a.exe.replace("\\", "/")
        if not (root / exe).is_file(): die(f"{exe} isn't in {root}")
        z = out / f"{tag}.zip"
        with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED) as zf:
            for d, dirs, names in os.walk(root):
                dirs[:] = [x for x in dirs if x.lower() not in SKIP and not (Path(d) / x).is_symlink()]
                for n in names:
                    q = Path(d) / n
                    if q.suffix.lower() in SECRET or n.lower() == ".env" or q.is_symlink(): print("left out:", q); continue
                    zf.write(q, q.relative_to(root).as_posix())
        size = z.stat().st_size
        if size > LIMIT: die("the packed game is over 2 GB, which is more than GitHub accepts in one file.")
        if a.push and size > PUSH_LIMIT: die("the packed game is over 95 MB, which is too big for --push. Have the person drop it onto the launcher instead.")
        h = hashlib.sha256()
        with open(z, "rb") as fh:
            for b in iter(lambda: fh.read(1 << 20), b""): h.update(b)
        g |= {"kind": "app", "exe": exe, "url": at + z.name, "sha256": h.hexdigest(), "size": size}; files.append(z)
    if a.cover:
        c = Path(a.cover); ext = c.suffix.lower()
        if ext not in (".png", ".jpg", ".jpeg", ".webp") or c.stat().st_size > 6 * 1024 * 1024: die("the cover needs to be a PNG, JPG or WebP under 6 MB.")
        t = out / f"{tag}{ext}"; shutil.copy(c, t); g["art"] = at + t.name; files.append(t)
    elif before.get("art"): g["art"] = before["art"]
    f["games"] = [x for x in f["games"] if x["id"] != gid] + [g]; f["seq"] = max(int(f["seq"]) + 1, int(time.time()))
    (out / "games.json").write_text(seal(f, k, "feed"), encoding="utf-8"); files.append(out / "games.json")
    title = f"{a.name} {a.version}"
    if a.push:
        push(p["repo"], files, title)
        print(f"Published {title} on the {BRANCH} branch. If you've been approved, it shows up in everyone's launcher within about 10 minutes.")
    elif a.upload:
        if not shutil.which("gh"): die("--upload needs the GitHub tool: https://cli.github.com, then 'gh auth login'")
        subprocess.run(["gh", "release", "create", tag, "--repo", p["repo"], "--title", title, "--notes", a.notes or title, "--latest", *map(str, files)], check=True)
        print(f"Published {title}. If you've been approved, it shows up in everyone's launcher next time they open it.")
    else: print(f"Packed in {out}. Make a release with the tag {tag}, marked as latest, and attach: " + ", ".join(x.name for x in files) + f"\nhttps://github.com/{p['repo']}/releases/new?tag={tag}")

def picture(a):
    p, k = profile(); gid = clean_id(a.name); f = live_feed(p, k); g = next((x for x in f["games"] if x["id"] == gid), None)
    if not g: die(f"{a.name} isn't published yet.")
    c = Path(a.cover); ext = c.suffix.lower()
    if ext not in (".png", ".jpg", ".jpeg", ".webp") or c.stat().st_size > 6 * 1024 * 1024: die("the picture needs to be a PNG, JPG or WebP under 6 MB.")
    tag = f"{gid}-picture-{int(time.time())}"; out = Path("kf-upload") / tag; out.mkdir(parents=True); t = out / f"{tag}{ext}"; shutil.copy(c, t)
    g["art"] = (f"https://raw.githubusercontent.com/{p['repo']}/{BRANCH}/" if a.push else f"https://github.com/{p['repo']}/releases/download/{tag}/") + t.name; g.pop("icon", None)
    f["seq"] = max(int(f["seq"]) + 1, int(time.time())); (out / "games.json").write_text(seal(f, k, "feed"), encoding="utf-8"); files = [t, out / "games.json"]; title = f"New picture for {g['name']}"
    if a.push: push(p["repo"], files, title)
    elif a.upload: subprocess.run(["gh", "release", "create", tag, "--repo", p["repo"], "--title", title, "--notes", title, "--latest", *map(str, files)], check=True)
    else: print(f"Packed in {out}. Attach both files to a release tagged {tag}, marked as latest."); return
    print(title + ": done.")

def push(repo, files, title):
    """Puts the files on their own branch with plain git, for when making a GitHub release isn't possible."""
    url = os.environ.get("KF_GIT", f"https://github.com/{repo}")
    with tempfile.TemporaryDirectory() as d:
        git = lambda *c, ok=True: subprocess.run(["git", "-C", d, *c], check=ok, capture_output=not ok)
        git("init", "-q"); git("remote", "add", "origin", url)
        if git("fetch", "-q", "--depth", "1", "origin", BRANCH, ok=False).returncode == 0: git("checkout", "-q", "-b", BRANCH, "FETCH_HEAD")
        elif subprocess.run(["git", "ls-remote", url], capture_output=True).returncode != 0: die(f"can't reach {url} with git.")
        else: git("checkout", "-q", "--orphan", BRANCH)
        for f in files: shutil.copy(f, d)
        git("add", "-A"); git("-c", "user.name=kf_publish", "-c", "user.email=noreply@github.com", "commit", "-q", "-m", title); git("push", "-q", "origin", BRANCH)

def show(a):
    p, k = profile(); print(f"{p['name']}, github.com/{p['repo']}")
    for g in live_feed(p, k)["games"]: print(f"  {g['name']} {g['version']} ({g['kind']})")

r = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); s = r.add_subparsers(required=True)
q = s.add_parser("setup"); q.add_argument("--name", required=True); q.add_argument("--repo", required=True); q.add_argument("--key", help="use an existing maker-key.pem, for example from the launcher"); q.set_defaults(go=setup)
q = s.add_parser("publish"); q.set_defaults(go=publish)
for x in ("name", "version"): q.add_argument("--" + x, required=True)
for x in ("folder", "exe", "url", "line", "notes", "cover", "players"): q.add_argument("--" + x)
q.add_argument("--upload", action="store_true"); q.add_argument("--push", action="store_true", help="use plain git instead of a release")
q = s.add_parser("picture"); q.add_argument("--name", required=True); q.add_argument("--cover", required=True); q.add_argument("--upload", action="store_true"); q.add_argument("--push", action="store_true"); q.set_defaults(go=picture)
s.add_parser("list").set_defaults(go=show)
if __name__ == "__main__":
    a = r.parse_args(); a.go(a)
