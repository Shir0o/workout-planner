# Forma marketing site

Static, self-contained pages for the Forma landing page, privacy policy, and terms. There is no build step, no package manager, and no JavaScript. Open the files directly or serve the folder.

## Preview locally

From the repository root:

```bash
python3 -m http.server 8000 --directory site
```

Then open `http://localhost:8000/` in a browser. The privacy and terms pages are at `/privacy.html` and `/terms.html`.

You can also open `site/index.html` directly. Relative links between the three pages work from the filesystem, but a local server is closer to production.

## Before publishing

Every item below must be replaced or confirmed. See `docs/marketing/launch-checklist.md` for the store-side work.

- [ ] **Domain.** Replace every `YOUR_DOMAIN` in `site/index.html`, `site/privacy.html`, and `site/terms.html`. It appears in the canonical link, the Open Graph URL, and the support email. Use the real production domain.
- [ ] **Support email.** Replace `support@YOUR_DOMAIN` with a monitored mailbox in all three pages.
- [ ] **Legal entity.** Replace `[LEGAL ENTITY NAME]` in `site/privacy.html` and `site/terms.html`. This is the data controller and the operator of the service.
- [ ] **Registered address.** Replace `[REGISTERED ADDRESS]` in `site/privacy.html` and `site/terms.html`.
- [ ] **Governing law.** Replace the `[GOVERNING LAW]` placeholder in `site/terms.html` after legal review.
- [ ] **Store links.** Replace the two placeholder slots in `site/index.html` under `#get-forma` with the real App Store and Google Play URLs. They are marked with an HTML comment. Do not publish the page with "Link at launch" visible.
- [ ] **Pricing and trial.** Confirm the site copy matches the live store products: `$4.99/month`, `$29.99/year`, 7-day free trial, and the product IDs in `docs/marketing/launch-checklist.md`.
- [ ] **Hosting.** Publish `site/` at a public HTTPS URL. The privacy policy and terms URLs must be reachable from the App Store and Play Console listings.
- [ ] **Real screenshots.** The hero uses a CSS interface preview, labelled as a preview. If you replace it with a real screenshot, add meaningful alt text and keep the same dimensions to avoid layout shift.
- [ ] **Legal review.** Have the privacy policy and terms reviewed for your jurisdiction. The liability cap, governing law, and controller details are drafts, not legal advice.
- [ ] **Analytics decision.** The current build has no third-party analytics. If analytics are added, update section 05 of `site/privacy.html`, the Free card copy in `site/index.html`, the App Store privacy answers, and the Play data safety form before shipping.

## Checks

The pages are plain HTML with inline CSS. To check that the markup parses and the tags balance, run:

```bash
python3 - <<'PY'
from html.parser import HTMLParser
from pathlib import Path

VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"}

class Checker(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.stack = []
        self.errors = []

    def handle_starttag(self, tag, attrs):
        if tag not in VOID:
            self.stack.append((tag, self.getpos()))

    def handle_startendtag(self, tag, attrs):
        pass

    def handle_endtag(self, tag):
        if tag in VOID:
            return
        if not self.stack:
            self.errors.append(f"stray </{tag}> at {self.getpos()}")
            return
        open_tag, pos = self.stack[-1]
        if open_tag != tag:
            self.errors.append(f"expected </{open_tag}> for {pos}, got </{tag}> at {self.getpos()}")
            return
        self.stack.pop()

for path in sorted(Path("site").glob("*.html")):
    checker = Checker()
    checker.feed(path.read_text(encoding="utf-8"))
    checker.close()
    if checker.errors or checker.stack:
        print(f"FAIL {path}")
        for error in checker.errors:
            print("  " + error)
        for tag, pos in checker.stack:
            print(f"  unclosed <{tag}> at {pos}")
    else:
        print(f"OK   {path}")
PY
```

Check the copy rules as well:

```bash
python3 - <<'PY'
from pathlib import Path
bad = set(map(chr, [0x2014, 0x2013, 0x2018, 0x2019, 0x201C, 0x201D]))
for path in sorted(Path("site").glob("*.html")):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if bad.intersection(line):
            print(f"{path}:{number}: {line}")
PY
```

## Files

- `site/index.html` is the landing page.
- `site/privacy.html` is the privacy policy, last updated 2026-10-24.
- `site/terms.html` is the terms of use, last updated 2026-10-24.
- `site/README.md` is this file.
