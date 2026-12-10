"""Is a clipboard copy a password or a one-time code?

Password managers on Wayland do not all mark their copies (KeePassXC
does, Proton Pass and browser extensions do not), so clipboard.sh asks
this before anything is kept, and again when the history is listed.

    python3 clipboard_secret.py < copy     exit 0: secret, 1: keep it

A copy counts as secret when it is one line without spaces, is not a web
address, mail address or path, and either
  - is a 6 or 8 digit code (authenticator codes), or
  - is 8 to 128 characters with letters and digits and at least three of:
    lower case, upper case, digits, other signs (generated passwords and
    passphrases such as "Plunge-Sincere7-Gravity").
"""
import re
import sys

_ADDRESS = re.compile(r"^(?:[a-z][a-z0-9+.-]*://|www\.|mailto:|[/~.])|@[^@\s]+\.[a-z]{2,}$", re.I)


def looks_secret(text):
    t = text.strip()
    if not t or len(t) > 128 or re.search(r"\s", t) or _ADDRESS.search(t):
        return False
    if re.fullmatch(r"\d{6}|\d{8}", t):
        return True
    if len(t) < 8:
        return False
    lower = bool(re.search(r"[a-z]", t))
    upper = bool(re.search(r"[A-Z]", t))
    digit = bool(re.search(r"\d", t))
    other = bool(re.search(r"[^A-Za-z0-9]", t))
    return (lower or upper) and digit and (lower + upper + digit + other) >= 3


def main():
    data = sys.stdin.buffer.read(4096)
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return 1
    return 0 if looks_secret(text) else 1


if __name__ == "__main__":
    sys.exit(main())
