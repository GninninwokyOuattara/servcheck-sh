#!/bin/bash

trap "tput cnorm; tput rmcup; rm -rf $TEMP_DIR 2>/dev/null; kill ${TASKS[*]} 2>/dev/null; exit 1" INT TERM


URLS=("$@")
LENGTH=${#URLS[@]}
TASKS=()
TASKS_COMPLETED=0

TEMP_DIR=$(mktemp -d)
TEMP_FILE_TEMPLATE="s_check"
TEMP_FILES=()

REQUEST_OUTPUT_FORMAT="%s\n%s\n%s\n%s\n%s\n%s\n%s\n"
REPORT_FORMAT="%-10s %-30s %-15s %-30s %-15s %-15s %-15s %-15s\n" #status, url, code, server, dns lookup, connect, total time
REPORT_UP_FORMAT="\033[0;32m%-10s\033[0m %-30s %-15s %-30s %-15s %-15s %-15s %-15s\n" #status, url, code, server, dns lookup, connect, total time
REPORT_DOWN_FORMAT="\033[0;31m%-10s\033[0m %-30s %-15s %-30s %-15s %-15s %-15s %-15s\n" #same but status is red


SPIN_CHARS=( "/" "-" "\\" "|" )

# Do request, parse results, save result to file.
curling() {
    local output_file=$1
    local url=$2

    printf "$REQUEST_OUTPUT_FORMAT" "RUNNING" "$url" "-" "-" "-" "-" "-" > "$output_file"

    local output=$(curl -L -s -o /dev/null -w "%{url}\n%{http_code}\n%header{server}\n%{time_namelookup}\n%{time_connect}\n%{time_total}"  -X GET "$url")
    local arr=()

    while IFS= read -r line; do
        arr+=("$line")
    done <<< "$output"

    local state="UP"
    local url="${arr[0]}"
    local code="${arr[1]}"
    local server="${arr[2]}"
    local dns_lookup="$(echo "${arr[3]} * 1000" | bc | cut -d '.' -f 1) ms"
    local handshake="$(echo "${arr[4]} * 1000" | bc | cut -d '.' -f 1) ms"
    local time="$(echo "${arr[5]} * 1000" | bc | cut -d '.' -f 1) ms"
    
    if [[ "${arr[1]}" == "000" ]]; then
        state="DOWN"
    elif [[ "${arr[1]}" -ge 500 ]]; then
        state="DOWN"
    fi

    # truncate server
    if [ -z "$server" ]; then
        server="-"
    elif [ ${#server} -gt 30 ]; then
        server="${server:0:27}..."
    fi


    # truncate url
    if [ ${#url} -gt 30 ]; then
        url="${url:0:27}..."
    fi

    

    printf "$REQUEST_OUTPUT_FORMAT" "$state" "$url" "$code" "$server" "$dns_lookup" "$handshake" "$time" > "$output_file" 2> /dev/null
    
}

# Count number of completed tasks (curlings)
check_completed() {
    local count=0
    for task_pid in "${TASKS[@]}"; do
        if ! kill -0 "$task_pid" 2>/dev/null; then
            let count+=1
        fi
    done

    TASKS_COMPLETED=$count
}

# Print report
print_report(){
    for file in "${TEMP_FILES[@]}"; do
        result=$(<$file)
        arr=()
        while IFS= read -r line; do
            arr+=("$line")
        done <<< "$result"

        if [[ "${arr[0]}" == "UP" ]]; then
            printf "$REPORT_UP_FORMAT" "${arr[0]}" "${arr[1]}" "${arr[2]}" "${arr[3]}" "${arr[4]}" "${arr[5]}" "${arr[6]}"
        elif [[ "${arr[0]}" == "DOWN" ]]; then
            printf "$REPORT_DOWN_FORMAT" "${arr[0]}" "${arr[1]}" "${arr[2]}" "${arr[3]}" "${arr[4]}" "${arr[5]}" "${arr[6]}"
        else
            printf "$REPORT_FORMAT" "[${SPIN_CHARS[$spinner_idx]}]" "${arr[1]}" "${arr[2]}" "${arr[3]}" "${arr[4]}" "${arr[5]}" "${arr[6]}"
        fi
    done

}

# Report header.
tput smcup
tput clear
tput civis
printf "$REPORT_FORMAT" "STATUS" "URL" "HTTP CODE" "SERVER" "DNS LOOKUP" "HANDSHAKE" "TOTAL TIME"


# Spawning the tasks
START_TIME=$(date +%s%N)
for (( i=0; i < LENGTH; i++)); do
    file=$(mktemp "${TEMP_DIR}/${TEMP_FILE_TEMPLATE}.XXXXXX")
    TEMP_FILES+=($file)
    curling $file ${URLS[$i]} $START_TIME &
    TASKS+=($!)
done

# Printing the report
spinner_idx=0
while [ "$TASKS_COMPLETED" -lt "$LENGTH" ]; do
    tput cup 1 0
    check_completed
    report=()
    print_report
    spinner_idx=$(( (spinner_idx+1) % 4 ))
    sleep 0.1
done



wait "${TASKS[@]}"
tput cnorm
tput rmcup 


printf "$REPORT_FORMAT" "STATUS" "URL" "HTTP CODE" "SERVER" "DNS LOOKUP" "HANDSHAKE" "TOTAL TIME"
print_report
