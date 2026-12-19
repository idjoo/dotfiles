"""Use T3's GitHub account rules without changing the active CLI login."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

gh, git, *args = sys.argv[1:]


def target():
    for i, arg in enumerate(args):
        if arg == "--":
            break
        if arg in ("-R", "--repo"):
            return args[i + 1] if i + 1 < len(args) else ""
        if arg.startswith("--repo="):
            return arg[7:]
        if arg.startswith("-R") and len(arg) > 2:
            return arg[2:]
    if args[0] == "api":
        for arg in args[1:]:
            match = re.match(r"^/?(?:repos|orgs)/([\w.-]+)(?:/([\w.-]+))?", arg)
            if match:
                return "/".join(filter(None, match.groups()))
    if len(args) > 2:
        if args[2].startswith("https://github.com/"):
            return args[2]
        if (args[0] == "repo" and args[1] in ("view", "clone", "fork", "list", "delete", "create")
                and not args[2].startswith("-")):
            return args[2]
    if os.getenv("GH_REPO"):
        return os.environ["GH_REPO"]
    result = subprocess.run([git, "remote", "get-url", "origin"], capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else ""


def account():
    if not args or args[0] in ("auth", "version", "--version", "completion"):
        return None
    if os.getenv("GH_TOKEN") or os.getenv("GITHUB_TOKEN") or os.getenv("GH_HOST", "github.com") != "github.com":
        return None
    if any(arg == "--hostname" or arg.startswith("--hostname=") for arg in args):
        return None
    home = Path(os.getenv("T3CODE_HOME") or Path.home() / ".t3")
    try:
        settings = json.loads((home / "userdata/settings.json").read_text())
        rules = settings["sourceControlHosts"]["github"]["hosts"]["github.com"]
    except (OSError, KeyError, ValueError):
        return None
    if not rules.get("enabled", True):
        return None
    repo = re.sub(r"^(?:(?:https?|ssh)://)?(?:[^/@]+@)?github\.com[/:]", "", target().lower())
    parts = repo.rstrip("/").removesuffix(".git").split("/")
    if not re.fullmatch(r"[a-z0-9-]+", parts[0]):
        return None
    key = "/".join(parts[:2])
    return (rules.get("repositories", {}).get(key)
            or rules.get("owners", {}).get(parts[0]) or rules.get("account"))


login = account()
if login:
    token = subprocess.run([gh, "auth", "token", "--hostname", "github.com", "--user", login],
                           stdout=subprocess.PIPE, text=True)
    if token.returncode or not token.stdout.strip():
        sys.exit(f"Could not load the GitHub login {login}")
    os.environ["GH_TOKEN"] = token.stdout.strip()
os.execv(gh, [gh, *args])
