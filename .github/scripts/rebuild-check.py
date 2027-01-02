"""Decides whether rebuild.yml needs to rebuild: does the published image lack anything a new build
would have? A candidate build must exist as image:smoke."""

import difflib
import json
import os
import pathlib
import re
import subprocess

image = os.environ["IMAGE"] + ":latest"
force = os.environ["FORCE"] == "true"


def final_base(path):
    """The real image under the last stage, following stage names."""
    args, stages, last = {}, {}, None
    for line in pathlib.Path(path).read_text(encoding="utf-8").splitlines():
        if last is None and (m := re.match(r"ARG\s+(\w+)=(\S+)", line, re.I)):
            args[m[1]] = m[2].strip("\"'")
        if m := re.match(r"FROM\s+(?:--\S+\s+)*(\S+)(?:\s+AS\s+(\S+))?", line, re.I):
            ref = re.sub(r"\$\{?(\w+)\}?", lambda v: args[v[1]], m[1])
            last = stages.get(ref.lower(), ref)
            if m[2]:
                stages[m[2].lower()] = last
    return last


def layers(ref):
    """Each platform's layer digests."""
    out = subprocess.run(
        ["docker", "buildx", "imagetools", "inspect", "--format", "{{json .Image}}", ref],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    found = json.loads(out)
    configs = [found] if "rootfs" in found else found.values()
    result = {}
    for c in configs:
        if c.get("os") in (None, "", "unknown"):
            continue
        variant = c.get("variant", "")
        if (c["architecture"], variant) == ("arm64", "v8"):
            variant = ""
        result[(c["os"], c["architecture"], variant)] = c["rootfs"]["diff_ids"]
    return result


def base_is_current(base):
    ours, theirs = layers(image), layers(base)
    if not ours or not all(theirs.get(p) for p in ours):
        raise ValueError("no layers to compare for every published platform")
    return all(d[: len(theirs[p])] == theirs[p] for p, d in ours.items())


def contents(ref):
    """The packages and toolchain versions in an image."""
    script = pathlib.Path(__file__).with_name("contents.sh")
    result = subprocess.run(["bash", script, ref], check=True, capture_output=True, text=True)
    lines = result.stdout.splitlines()
    if not lines:
        raise ValueError(f"{ref} has no contents to compare")
    return sorted(lines)


changes = []
try:
    base = final_base(os.environ["DOCKERFILE"])
    if not base_is_current(base):
        needed, why = True, f"`{image}` is behind the current `{base}`."
    else:
        subprocess.run(["docker", "pull", "--quiet", image], check=True, capture_output=True)
        diff = difflib.unified_diff(contents(image), contents("image:smoke"), n=0, lineterm="")
        changes = [line for line in diff if not line.startswith(("---", "+++", "@@"))]
        needed = bool(changes)
        why = f"`{image}` has the current `{base}` and the same contents as a new build."
        if needed:
            why = "Its contents have updates."
except Exception as e:
    needed, why = True, f"The comparison failed ({type(e).__name__}: {e})."

rebuild = force or needed
if force:
    why += " Force was set."
with open(os.environ["GITHUB_OUTPUT"], "a") as f:
    f.write(f"rebuild={str(rebuild).lower()}\n")
result = f"{'**Rebuilding.**' if rebuild else '**Skipped.**'} {why}\n"
if changes:
    result += "\n```diff\n" + "\n".join(changes[:100]) + "\n```\n"
print(result)
with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
    f.write(result + "\n")
