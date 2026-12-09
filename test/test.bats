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

@test "it should use the trento namespace by default" {
	run bash ./trento-support.sh --output stdout --collect kubernetes

	[[ "$output" == *"kubectl get pods -n trento"* ]]
}

@test "it should use the namespace of TRENTO_K8S_NAMESPACE" {
	TRENTO_K8S_NAMESPACE=default run bash ./trento-support.sh --output stdout --collect kubernetes

	[[ "$output" == *"kubectl get pods -n default"* ]]
}

@test "it should prefer the -n option to TRENTO_K8S_NAMESPACE" {
	TRENTO_K8S_NAMESPACE=default run bash ./trento-support.sh --output stdout --collect kubernetes -n suse-trento

	[[ "$output" == *"kubectl get pods -n suse-trento"* ]]
}

@test "it should collect the logs of the other chart components" {
	run bash ./trento-support.sh --output stdout --collect kubernetes -n trento

	[[ "$output" == *"kubectl logs sts/trento-server-postgresql -n trento"* ]]
	[[ "$output" == *"kubectl logs sts/trento-server-rabbitmq -n trento"* ]]
	[[ "$output" == *"kubectl logs deploy/trento-server-prometheus-server -n trento"* ]]
	[[ "$output" == *"kubectl logs deploy/trento-server-mcp-server -n trento"* ]]
}

@test "it should collect the pod descriptions and the events" {
	run bash ./trento-support.sh --output stdout --collect kubernetes -n trento

	[[ "$output" == *"kubectl describe pods -n trento"* ]]
	[[ "$output" == *"kubectl get events -n trento"* ]]
}

@test "it should go on when a component is not deployed" {
	printf '#!/bin/sh\ncase "$*" in *mcp-server*) echo "Error from server (NotFound)" >&2; exit 1 ;; *) echo "kubectl $*" ;; esac\n' >"$STUBS/kubectl"
	run bash ./trento-support.sh --output stdout --collect kubernetes -n trento

	[ "$status" -eq 0 ]
	[[ "$output" == *"Error from server (NotFound)"* ]]
	[[ "$output" == *"kubectl get events -n trento"* ]]
}
