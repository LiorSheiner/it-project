Lior Sheiner
Yaron Besser

https://github.com/LiorSheiner/it-project

## Automatic collection (cron)

The project runs on the course server under the user `lior.sheiner`, in `~/project`. cron runs `bin/collect.sh` every day at 14:00 Israel time, after both chains publish, and adds all output and errors to a log:

```
0 14 * * * /home/lior.sheiner/project/bin/collect.sh >> /home/lior.sheiner/collect.log 2>&1
```

On 01.12.2026 cron ran it on time: the log shows 3 saved files, and `raw/2026-12-01/` has `0100.xml.gz`, `0310.xml.gz` and `1200.csv`.

## What broke and how we handled it

1. Only the Bank of Israel file was saved (27.11.2026). In our Linux VM the first `collect.sh` saved no Shufersal or Carrefour file. The cause was the `date` command that turns the publish time (Israel time) into the UTC file name: when we ran the script in the VM, it did not accept the time zone format (we did not keep the exact error message). We split it into two standard `date` steps (Israel time to seconds, seconds to UTC) and added a check that prints an error if the result is empty, so a failed conversion shows up in the log instead of a silent missing file.

2. The script could get stuck or leave half files in raw/ (30.11.2026). Before moving to the server we saw that `curl` wrote straight into `raw/` with no time limit, which breaks chapter 9 of the contract. We added time limits to `curl`, and a `fetch` function that downloads to `tmp/`, checks the file (`gzip -t` or the csv header) and only then moves it to `raw/` with `mv`. `mv` on the same disk is one step, so `raw/` never sees a half file. It also skips files that already exist and exits with 1 if a source failed.

3. The server clock is not UTC (30.11.2026). `date` on the server printed IST. We kept the script as it is and set cron to hour 14, so it runs at 14:00 Israel time (12:00 UTC in winter). File names stay in UTC because the script uses `date -u`.
