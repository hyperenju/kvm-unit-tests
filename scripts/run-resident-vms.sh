#!/usr/bin/env bash

set -euo pipefail

count="${1:-1}"
kernel="${KERNEL:-x86/resident.flat}"
vm_cmd="${VM_CMD:-./x86/run {kernel}}"
ready_timeout="${READY_TIMEOUT:-10}"
logdir="${LOGDIR:-logs/resident-$(date +%Y%m%d-%H%M%S)}"

pids=()
ready_count=0
failed_id=

usage()
{
	echo "Usage: $0 [COUNT]"
	echo
	echo "Environment:"
	echo "  KERNEL=$kernel"
	echo "  VM_CMD=$vm_cmd"
	echo "  READY_TIMEOUT=$ready_timeout"
	echo "  LOGDIR=$logdir"
	echo
	echo "VM_CMD may use {kernel} and {id} placeholders."
}

cleanup()
{
	local pid

	trap - INT TERM EXIT

	for pid in "${pids[@]}"; do
		if kill -0 "$pid" 2>/dev/null; then
			kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
		fi
	done

	for pid in "${pids[@]}"; do
		wait "$pid" 2>/dev/null || true
	done
}

terminate()
{
	cleanup
	exit 130
}

wait_ready()
{
	local pid="$1"
	local log="$2"
	local deadline=$((SECONDS + ready_timeout))

	while (( SECONDS < deadline )); do
		if grep -q "RESIDENT_READY" "$log" 2>/dev/null; then
			return 0
		fi
		if ! kill -0 "$pid" 2>/dev/null; then
			return 1
		fi
		sleep 0.1
	done

	return 1
}

start_vm()
{
	local id="$1"
	local log="$logdir/vm-$id.log"
	local cmd="$vm_cmd"
	local pid

	cmd="${cmd//\{kernel\}/$kernel}"
	cmd="${cmd//\{id\}/$id}"

	setsid bash -c "exec $cmd" >"$log" 2>&1 &

	pid=$!
	pids+=("$pid")

	if wait_ready "$pid" "$log"; then
		printf 'vm %d ready pid=%d log=%s\n' "$id" "$pid" "$log"
		return 0
	fi

	printf 'vm %d failed to become ready pid=%d log=%s\n' \
		"$id" "$pid" "$log" >&2
	return 1
}

case "$count" in
	-h|--help)
		usage
		exit 0
		;;
esac

if ! [[ "$count" =~ ^[0-9]+$ ]] || (( count < 1 )); then
	usage >&2
	exit 2
fi

if [ ! -f "$kernel" ]; then
	echo "Kernel '$kernel' not found. Build it first, e.g. 'make x86/resident.flat'." >&2
	exit 2
fi

mkdir -p "$logdir"
trap terminate INT TERM
trap cleanup EXIT

echo "Starting $count resident VM(s); logs in $logdir"

for ((i = 1; i <= count; i++)); do
	if start_vm "$i"; then
		ready_count=$i
	else
		failed_id=$i
		break
	fi
done

if [ -n "$failed_id" ]; then
	echo "Ready VM(s): $ready_count/$count; failed at vm $failed_id"
	exit 1
fi

echo "All $count VM(s) ready. Press Ctrl-C to stop them."

while :; do
	sleep 3600 &
	wait $! || true
done
