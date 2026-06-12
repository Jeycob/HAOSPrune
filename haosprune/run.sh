#!/usr/bin/with-contenv bashio
set -Eeuo pipefail

SUPERVISOR_API_URL="http://supervisor"
stop_requested="false"
sleep_pid=""

interval_hours=""
run_on_start=""
skip_when_jobs_running=""
repair_timeout_seconds=""

shutdown() {
    stop_requested="true"
    if [[ -n "${sleep_pid}" ]]; then
        kill "${sleep_pid}" 2>/dev/null || true
    fi
}

trap shutdown TERM INT

is_int_at_least() {
    local value="${1}"
    local minimum="${2}"

    [[ "${value}" =~ ^[0-9]+$ ]] && (( 10#${value} >= minimum ))
}

read_config() {
    interval_hours="$(bashio::config 'interval_hours')"
    run_on_start="$(bashio::config 'run_on_start')"
    skip_when_jobs_running="$(bashio::config 'skip_when_jobs_running')"
    repair_timeout_seconds="$(bashio::config 'repair_timeout_seconds')"

    if ! is_int_at_least "${interval_hours}" 1; then
        bashio::log.warning "Invalid interval_hours=${interval_hours}; using 24."
        interval_hours="24"
    fi

    if ! is_int_at_least "${repair_timeout_seconds}" 60; then
        bashio::log.warning "Invalid repair_timeout_seconds=${repair_timeout_seconds}; using 3600."
        repair_timeout_seconds="3600"
    fi

    if [[ "${run_on_start}" != "true" ]]; then
        run_on_start="false"
    fi

    if [[ "${skip_when_jobs_running}" != "false" ]]; then
        skip_when_jobs_running="true"
    fi
}

api_request() {
    local method="${1}"
    local path="${2}"
    local output_file="${3}"
    local timeout_seconds="${4:-30}"

    curl \
        --silent \
        --show-error \
        --fail \
        --connect-timeout 10 \
        --max-time "${timeout_seconds}" \
        --request "${method}" \
        --header "Authorization: Bearer ${SUPERVISOR_TOKEN}" \
        --header "Content-Type: application/json" \
        "${SUPERVISOR_API_URL}${path}" \
        --output "${output_file}"
}

supervisor_job_count() {
    local response_file
    local count

    response_file="$(mktemp)"

    if ! api_request "GET" "/jobs/info" "${response_file}" 30; then
        rm -f "${response_file}"
        echo "0"
        return
    fi

    count="$(jq -r '(.data.jobs // .jobs // []) | length' "${response_file}" 2>/dev/null || echo "0")"
    rm -f "${response_file}"

    if [[ "${count}" =~ ^[0-9]+$ ]]; then
        echo "${count}"
    else
        echo "0"
    fi
}

run_prune() {
    local response_file
    local job_count
    local result
    local body

    if [[ "${skip_when_jobs_running}" == "true" ]]; then
        job_count="$(supervisor_job_count)"
        if (( job_count > 0 )); then
            bashio::log.warning "Supervisor has ${job_count} active job(s); skipping this cleanup cycle."
            return
        fi
    fi

    response_file="$(mktemp)"
    bashio::log.info "Starting Supervisor repair/prune."

    if api_request "POST" "/supervisor/repair" "${response_file}" "${repair_timeout_seconds}"; then
        result="$(jq -r '.result // "ok"' "${response_file}" 2>/dev/null || echo "ok")"
        bashio::log.info "Supervisor repair/prune finished with result: ${result}."
    else
        body=""
        if [[ -s "${response_file}" ]]; then
            body="$(head -c 300 "${response_file}")"
        fi

        if [[ -n "${body}" ]]; then
            bashio::log.error "Supervisor repair/prune failed: ${body}"
        else
            bashio::log.error "Supervisor repair/prune failed."
        fi
    fi

    rm -f "${response_file}"
}

sleep_interruptible() {
    local remaining_seconds="${1}"
    local chunk_seconds

    while (( remaining_seconds > 0 )) && [[ "${stop_requested}" == "false" ]]; do
        chunk_seconds="300"
        if (( remaining_seconds < chunk_seconds )); then
            chunk_seconds="${remaining_seconds}"
        fi

        sleep "${chunk_seconds}" &
        sleep_pid="${!}"
        wait "${sleep_pid}" || true
        sleep_pid=""

        remaining_seconds=$((remaining_seconds - chunk_seconds))
    done
}

main() {
    local interval_seconds

    if [[ -z "${SUPERVISOR_TOKEN:-}" ]]; then
        bashio::log.fatal "SUPERVISOR_TOKEN is not available. Check hassio_api in config.yaml."
        exit 1
    fi

    read_config
    interval_seconds=$((interval_hours * 3600))

    bashio::log.info "HAOS Prune configured: interval=${interval_hours}h, run_on_start=${run_on_start}, skip_when_jobs_running=${skip_when_jobs_running}, timeout=${repair_timeout_seconds}s."

    if [[ "${run_on_start}" == "true" ]]; then
        run_prune
    fi

    while [[ "${stop_requested}" == "false" ]]; do
        sleep_interruptible "${interval_seconds}"

        if [[ "${stop_requested}" == "true" ]]; then
            break
        fi

        read_config
        interval_seconds=$((interval_hours * 3600))
        run_prune
    done

    bashio::log.info "HAOS Prune stopped."
}

main "$@"
