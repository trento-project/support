# SPDX-FileCopyrightText: SUSE LLC
# SPDX-License-Identifier: GPL-3.0-or-later

setup() {
	# Set the test root as the project root
	ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." >/dev/null 2>&1 && pwd)"

	pushd "$ROOT" || exit

	# Stand-ins for the cluster tools: each one prints the command it got
	STUBS="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$STUBS"
	for tool in helm kubectl jq yq; do
		printf '#!/bin/sh\necho "%s $*"\n' "$tool" >"$STUBS/$tool"
		chmod +x "$STUBS/$tool"
	done
	PATH="$STUBS:$PATH"

	unset TRENTO_K8S_NAMESPACE TRENTO_CHART_RELEASE_NAME
}

teardown() {
	popd || exit
}

@test "it should show help" {
	run ./trento-support.sh

	[[ "$output" == *"Usage:"* ]]
}

@test "it should keep every section in the output file" {
	cd "$BATS_TEST_TMPDIR" || exit
	run bash "$ROOT/trento-support.sh" --output file --collect all

	[ "$status" -eq 0 ]
	report=$(cat ./*_support.txt)
	[[ "$report" == *"helm version"* ]]
	[[ "$report" == *"kubectl get pods"* ]]
}

@test "it should write the collection errors to the output file" {
	printf '#!/bin/sh\nexit 1\n' >"$STUBS/yq"
	cd "$BATS_TEST_TMPDIR" || exit
	run bash "$ROOT/trento-support.sh" --output file --collect all

	[ "$(grep -c "Error 1 during 'base' collection" ./*_support.txt)" -eq 1 ]
	[[ "$output" != *"during 'base' collection"* ]]
}

@test "it should use the namespace of the kubectl context" {
	printf '#!/bin/sh\ncase "$*" in "config view"*) echo trento ;; *) echo "kubectl $*" ;; esac\n' >"$STUBS/kubectl"
	run bash ./trento-support.sh --output stdout --collect kubernetes

	[[ "$output" == *"kubectl get pods -n trento"* ]]
}

@test "it should use the default namespace when the kubectl context has none" {
	printf '#!/bin/sh\ncase "$*" in "config view"*) ;; *) echo "kubectl $*" ;; esac\n' >"$STUBS/kubectl"
	run bash ./trento-support.sh --output stdout --collect kubernetes

	[[ "$output" == *"kubectl get pods -n default"* ]]
}
