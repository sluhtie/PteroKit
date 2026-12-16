# Error reports

When a PteroKit run fails, PteroKit can send a short report to its developer, so problems in the script are found
and fixed faster. **Nothing is sent without asking**, and you see the whole report before you decide.

## How it works

1. A run fails, for example during the database step of an install.
2. PteroKit shows the report it would send and asks `Send this report? [Y/n]`. Enter sends it, `n` does not.
3. If you say yes, the report goes to `https://pterokit.cc/report` and you get a report ID. Mention it when you
   open an [issue](https://github.com/sluhtie/PteroKit/issues), so your report and the issue can be matched.

Nothing is sent when a run succeeds, when you stop it yourself (Ctrl+C or answering "no" to a question), or when
PteroKit runs without a terminal or with `--yes`, unless you add `--report`.

## What is in a report

| Field | Example |
|---|---|
| PteroKit version | `2.0.0` |
| Command | `update panel` |
| Where it stopped | stage `install-database`, line 1780, exit code 1 |
| System | `Ubuntu 24.04.1 LTS (x86_64)` |
| Panel, Wings, PHP version, web server | `v1.11.5 -> v2.0.0`, `1.13.6`, `8.3.6`, `nginx` |
| The error message | `Command failed (exit 1) at line 1780 during stage 'install-database'.` |
| The last 40 lines of the log | the output right before the error |

Before the report is shown, PteroKit replaces:

- your domains, host name, passwords, tokens and the Panel's `APP_KEY` with `<hidden>`
- e-mail addresses with `<email>` and IP addresses with `<ip>`
- host names in links with `<host>` (well-known download sites such as github.com stay)
- user names in `/home/...` paths

Read the report before sending it anyway. If anything in it is private, answer no.

## What is stored

Only the fields above, together with the time it arrived. **Your IP address is not stored**: it is only used for a
moment to stop one machine from sending hundreds of reports. Reports are deleted automatically after **90 days**.
They are stored with Cloudflare (Cloudflare D1, in the EU) and only the PteroKit maintainer can read them. The receiving code is
public in [`report-server/`](../report-server/).

## Turning it off or on

| You want | Do this |
|---|---|
| Never be asked | add `--no-report`, or set `PTEROKIT_NO_REPORT=1` or `DO_NOT_TRACK=1` in the environment |
| Send automatically, without asking (e.g. in your own automation) | add `--report` |

```bash
# never ask, for every run of this shell
export PTEROKIT_NO_REPORT=1
```
