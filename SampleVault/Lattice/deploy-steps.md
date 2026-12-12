# Deploy steps

Release Lattice from `main`. Related: [[architecture]] and [[rollback-plan]]. The *whole* release takes **ten minutes**; details are in the [release notes](https://wiki.example/lattice-releases).

## Checklist
- [x] Merge the release branch
- [x] Update the version in `Info.plist.in`
- [ ] Run the release script
- [ ] Try the zip on the work Mac

## Command
```zsh
# Ad-hoc signing is the default
SIGN_MODE=adhoc scripts/release.sh
```

## Environments
| Env | URL | Owner |
|---|---|---|
| Dev | dev.lattice.example | Me |
| Prod | lattice.example | Me |

> Deploys happen on Tuesdays, never on Fridays.

## Icon
![Lattice icon](assets/lattice-icon.png)
