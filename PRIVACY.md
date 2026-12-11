# Privacy

Snip edits your videos on your Mac. They never leave it.

- No account, no sign-in.
- No analytics, no crash reporting, no tracking of any kind.
- No third-party code: Snip is built only on Apple's frameworks.

## The one network request

At launch (after 10 seconds) and then once a day, Snip asks GitHub for its latest release:

`GET https://api.github.com/repos/sidalidev/snip/releases/latest`

When a newer version exists, it downloads that release's zip and signature from GitHub. The requests carry no identifier: no cookie, no device ID, only a `User-Agent: Snip/<version>` header. GitHub sees your IP address, as with any visit to github.com.

Snip doesn't know which videos you open and couldn't tell anyone.
