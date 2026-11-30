#!/bin/bash
# collect.sh - saves one sample of each project source under raw/YYYY-mm-dd/HHMM.ext (UTC)

cd "$(dirname "$0")/.."

# Downloads go to tmp/ first. A file is moved into raw/ only after the download
# finished and the file passed a check, so raw/ never holds half-written files.
# tmp/ is inside the project, so mv is on the same disk and happens in one step.
mkdir -p tmp

# failed stays 0 only if every source was saved; the script exits with it at the end
failed=0

# fetch is a function: the same steps are needed for all 3 sources, so they are
# written once here and the function is called 3 times below (once per source).
# Usage: fetch URL DEST
#   $1 = URL to download, $2 = path of the file in raw/
# It downloads URL to a temp file, checks it, and only then moves it to DEST.
# Returns 0 on success, 1 on failure.
fetch() {
    url="$1"
    dest="$2"
    # raw/ is append-only: if this file was already saved, do not download or overwrite it
    if [ -e "$dest" ]; then
        echo "already saved $dest"
        return 0
    fi
    tmp=$(mktemp tmp/download.XXXXXX) || return 1
    if ! curl -fsS -L --connect-timeout 10 --max-time 120 "$url" > "$tmp"; then
        echo "download failed: $dest"
        rm -f "$tmp"
        return 1
    fi
    case "$dest" in
        *.gz)
            # a cut or wrong file is not a valid gzip archive
            if ! gzip -t "$tmp" 2>/dev/null; then
                echo "not a valid gzip file: $dest"
                rm -f "$tmp"
                return 1
            fi
            ;;
        *.csv)
            # the Bank of Israel file must start with its header and have at least one data row
            if ! head -1 "$tmp" | grep -q "TIME_PERIOD" || [ "$(wc -l < "$tmp")" -lt 2 ]; then
                echo "not a valid csv file: $dest"
                rm -f "$tmp"
                return 1
            fi
            ;;
    esac
    mkdir -p "$(dirname "$dest")"
    mv "$tmp" "$dest"
    echo "saved $dest"
}

# Shufersal 290: read the file list of the store and take the newest PriceFull link
url=$(curl -fsS -L --connect-timeout 10 --max-time 120 "https://prices.shufersal.co.il/FileObject/UpdateCategory?catID=2&storeId=290" | grep -o 'https://pricesprodpublic[^"]*' | sed 's/&amp;/\&/g' | sort | tail -1)
if [ -z "$url" ]; then
    echo "Shufersal: no file found"
    failed=1
else
    name=$(echo "$url" | grep -o 'PriceFull[0-9-]*')
    day=$(echo "$name" | cut -d "-" -f 4)     # 20261127
    time=$(echo "$name" | cut -d "-" -f 5)    # 040048 (Israel time)
    local_time="$(echo "$day" | cut -c 1-4)-$(echo "$day" | cut -c 5-6)-$(echo "$day" | cut -c 7-8) $(echo "$time" | cut -c 1-2):$(echo "$time" | cut -c 3-4)"
    seconds=$(TZ=Asia/Jerusalem date -d "$local_time" +%s)
    path=$(date -u -d "@$seconds" +%F/%H%M)
    if [ -z "$seconds" ] || [ -z "$path" ]; then
        echo "Shufersal: could not convert the time $local_time"
        failed=1
    else
        # call the fetch function (defined at the top)
        echo -n "Shufersal: "
        fetch "$url" "raw/$path.xml.gz" || failed=1
    fi
fi

# Carrefour 437: read the file list and take the newest PriceFull file of the store
name=$(curl -fsS -L --connect-timeout 10 --max-time 120 "https://prices.carrefour.co.il/" | grep -o 'PriceFull7290055700007-[0-9]*-437-[0-9]*-[0-9]*' | sort | tail -1)
if [ -z "$name" ]; then
    echo "Carrefour: no file found"
    failed=1
else
    day=$(echo "$name" | cut -d "-" -f 4)
    time=$(echo "$name" | cut -d "-" -f 5)
    local_time="$(echo "$day" | cut -c 1-4)-$(echo "$day" | cut -c 5-6)-$(echo "$day" | cut -c 7-8) $(echo "$time" | cut -c 1-2):$(echo "$time" | cut -c 3-4)"
    seconds=$(TZ=Asia/Jerusalem date -d "$local_time" +%s)
    path=$(date -u -d "@$seconds" +%F/%H%M)
    if [ -z "$seconds" ] || [ -z "$path" ]; then
        echo "Carrefour: could not convert the time $local_time"
        failed=1
    else
        # call the fetch function (defined at the top)
        echo -n "Carrefour: "
        fetch "https://prices.carrefour.co.il/$day/$name.gz" "raw/$path.xml.gz" || failed=1
    fi
fi

# Bank of Israel: USD/ILS and EUR/ILS of the last 7 days, file named by the run time (UTC)
start=$(date -u -d "-7 days" +%F)
path=$(date -u +%F/%H%M)
# call the fetch function (defined at the top)
echo -n "Bank of Israel: "
fetch "https://edge.boi.gov.il/FusionEdgeServer/sdmx/v2/data/dataflow/BOI.STATISTICS/EXR/1.0/RER_USD_ILS+RER_EUR_ILS?format=csv&startperiod=$start" "raw/$path.csv" || failed=1

# 0 = all sources saved, 1 = at least one source failed (cron log shows which)
exit $failed
