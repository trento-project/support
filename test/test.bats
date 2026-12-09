# SPDX-FileCopyrightText: SUSE LLC
# SPDX-License-Identifier: GPL-3.0-or-later

setup() {
	# Set the test root as the project root
	ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." >/dev/null 2>&1 && pwd)"

	pushd "$ROOT" || exit

	# Stand-ins for the cluster tools: each one prints the command it got.
	# helm lists no releases. jq is the real one
	STUBS="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$STUBS"
	for tool in helm kubectl yq; do
		printf '#!/bin/sh\necho "%s $*"\n' "$tool" >"$STUBS/$tool"
		chmod +x "$STUBS/$tool"
	done
	printf '#!/bin/sh\ncase "$*" in list*) echo "[]" ;; *) echo "helm $*" ;; esac\n' >"$STUBS/helm"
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

# helm prints a manifest with a Secret, a ConfigMap and a Deployment; yq is the real one
manifest_helm() {
	rm "$STUBS/yq"
	cat >"$STUBS/manifest.yaml" <<-'YAML'
		---
		apiVersion: v1
		kind: Secret
		metadata:
		  name: trento-server-rabbitmq
		data:
		  rabbitmq-password: c2VjcmV0LWluLWRhdGE=
		---
		apiVersion: v1
		kind: ConfigMap
		metadata:
		  name: trento-server-web-configmap
		data:
		  DATABASE_URL: ecto://trento_user:secret-in-url@db:5432/trento
		---
		apiVersion: apps/v1
		kind: Deployment
		metadata:
		  name: trento-server-web
		spec:
		  template:
		    spec:
		      containers:
		        - name: web
		          env:
		            - name: PGPASSWORD
		              value: secret-in-env
		            - name: LOG_LEVEL
		              value: info
	YAML
	printf '#!/bin/sh\ncase "$*" in "get manifest"*) cat "%s" ;; *) echo "helm $*" ;; esac\n' "$STUBS/manifest.yaml" >"$STUBS/helm"
}

# yq with the command line of the Python yq, a jq wrapper: "-s ." reads all the documents, "ea" is not an option
python_yq() {
	# shellcheck disable=SC2016 # the stand-in expands the variables when it runs
	printf '#!/bin/sh\ncase "$1" in\n--version) echo "yq 3.2.2" ;;\n-s) exec "%s" ea -o=json "[.]" ;;\nea) echo "jq: Unknown option -o" >&2; exit 2 ;;\n*) exec "%s" "$@" ;;\nesac\n' "$(command -v yq)" "$(command -v yq)" >"$STUBS/yq"
	chmod +x "$STUBS/yq"
}

@test "it should collect the manifest with the Go yq" {
	manifest_helm
	run bash ./trento-support.sh --output stdout --collect base -n trento

	[[ "$output" != *"lexer"* ]]
	[[ "$output" == *'"name": "trento-server-web"'* ]]
	[[ "$output" == *'"LOG_LEVEL"'* ]]
}

@test "it should collect the manifest with the Python yq of PackageHub" {
	manifest_helm
	python_yq
	run bash ./trento-support.sh --output stdout --collect base -n trento

	[[ "$output" != *"Unknown option"* ]]
	[[ "$output" == *'"name": "trento-server-web"'* ]]
	[[ "$output" == *'"DATABASE_URL": "ecto://trento_user:*REMOVED*@db:5432/trento"'* ]]
}

@test "it should mask the Secret data and the secret env values of the manifest" {
	manifest_helm
	run bash ./trento-support.sh --output stdout --collect base -n trento

	[[ "$output" == *'"rabbitmq-password": "*REMOVED*"'* ]]
	[[ "$output" != *"c2VjcmV0LWluLWRhdGE="* ]]
	[[ "$output" != *"secret-in-env"* ]]
	[[ "$output" == *'"value": "info"'* ]]
}

@test "it should mask the passwords in the URLs of the manifest" {
	manifest_helm
	run bash ./trento-support.sh --output stdout --collect base -n trento

	[[ "$output" != *"secret-in-url"* ]]
	[[ "$output" == *'"DATABASE_URL": "ecto://trento_user:*REMOVED*@db:5432/trento"'* ]]
}

@test "it should collect the helm values when the release has none" {
	rm "$STUBS/yq"
	cat >"$STUBS/helm" <<-'SH'
		#!/bin/sh
		case "$*" in
		"get values"*"-o yaml"*) echo null ;;
		"get values"*) printf 'USER-SUPPLIED VALUES:\nnull\n' ;;
		*) echo "helm $*" ;;
		esac
	SH
	run bash ./trento-support.sh --output stdout --collect base -n trento

	[ "$status" -eq 0 ]
	[[ "$output" != *"USER-SUPPLIED VALUES"* ]]
}

# helm lists the releases given as $1 (JSON)
releases_helm() {
	printf '%s\n' "$1" >"$STUBS/releases.json"
	printf '#!/bin/sh\ncase "$*" in "list -n trento -o json") cat "%s" ;; *) echo "helm $*" ;; esac\n' "$STUBS/releases.json" >"$STUBS/helm"
}

@test "it should use the trento-server release of the namespace" {
	releases_helm '[{"name":"nginx","chart":"nginx-1.0.0"},{"name":"my-trento","chart":"trento-server-3.2.0"}]'
	run bash ./trento-support.sh --output stdout --collect kubernetes -n trento

	[[ "$output" == *"kubectl logs deploy/my-trento-web -n trento"* ]]
}

@test "it should use the trento-server release name when the namespace has several" {
	releases_helm '[{"name":"trento-a","chart":"trento-server-3.2.0"},{"name":"trento-b","chart":"trento-server-3.1.0"}]'
	run bash ./trento-support.sh --output stdout --collect kubernetes -n trento

	[[ "$output" == *"kubectl logs deploy/trento-server-web -n trento"* ]]
}
