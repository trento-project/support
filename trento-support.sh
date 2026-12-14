#!/bin/bash

# SPDX-FileCopyrightText: SUSE LLC
# SPDX-License-Identifier: GPL-3.0-or-later

set -e

# K3s and the helm install script put kubectl and helm in /usr/local/bin, which is not in the PATH of sudo on SLES 16
PATH="$PATH:/usr/local/bin"
# K3s writes its kubeconfig to /etc/rancher/k3s/k3s.yaml, and sudo does not pass KUBECONFIG
if [[ -z ${KUBECONFIG:-} && ! -e $HOME/.kube/config && -r /etc/rancher/k3s/k3s.yaml ]]; then
	export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
fi

readonly ARGS=("$@")
declare -A VALID_FACILITIES=(
	["base"]="base"
	["kubernetes"]="kubernetes"
	["all"]="all"
)

# These two variables can be set from the env as its the
# supportconfig plugin wrapper doesn't allow for arguments
RELEASE_NAME=${TRENTO_CHART_RELEASE_NAME:-"trento-server"}
NAMESPACE=${TRENTO_K8S_NAMESPACE:-"trento"}
OUTPUT=/dev/stdout

indent() { sed 's/^/  /'; }

collect_base_system() {
	if [ "$COLLECT_K3S" != "false" ]; then
		echo "#==[ Command ]======================================#"
		echo "# k3s --version"
		k3s --version
	fi

	echo "#==[ Command ]======================================#"
	echo "# $(command -v helm) version"
	helm version

	check_release || return 0

	echo "#==[ Command ]======================================#"
	echo "# $(command -v helm) get hooks $RELEASE_NAME -n $NAMESPACE"
	helm get hooks "$RELEASE_NAME" -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v helm) get manifest $RELEASE_NAME -n $NAMESPACE"
	# PackageHub ships the Go yq, and on 15 SP4 to SP6 the Python yq too
	ALL_DOCUMENTS=(-s .)
	if yq --version 2>&1 | grep -q mikefarah; then ALL_DOCUMENTS=(ea -o=json '[.]'); fi
	# TODO: replace the masking with select(.kind != "Secret") once https://github.com/trento-project/helm-charts/issues/353 is fixed
	helm get manifest "$RELEASE_NAME" -n "$NAMESPACE" | yq "${ALL_DOCUMENTS[@]}" | jq 'walk(if type == "object" then del(.data."postgresql-password", .data."postgresql-postgres-password", .secretKeyRef, ."admin-user", ."admin-password", ."SMTP_PASSWORD", ."ADMIN_USER", ."ADMIN_PASSWORD", ."SECRET_KEY_BASE", ."ACCESS_TOKEN_ENC_SECRET", ."REFRESH_TOKEN_ENC_SECRET") else . end)' |
		jq 'walk(if type == "object" and .kind == "Secret" then (if .data then .data |= map_values("*REMOVED*") else . end) | (if .stringData then .stringData |= map_values("*REMOVED*") else . end) else . end)' |
		jq 'walk(if type == "object" and (.name | type) == "string" and has("value") and (.name | test("pass|secret|token|key"; "i")) then .value = "*REMOVED*" else . end)' |
		jq 'walk(if type == "string" then sub("^(?<scheme>[a-z][a-z0-9+.-]*://[^:/@]*:)[^@/]*@"; "\(.scheme)*REMOVED*@") else . end)'

	echo "#==[ Command ]======================================#"
	echo "# $(command -v helm) get notes $RELEASE_NAME -n $NAMESPACE"
	helm get notes "$RELEASE_NAME" -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v helm) get values $RELEASE_NAME -n $NAMESPACE -o yaml"
	helm get values "$RELEASE_NAME" -n "$NAMESPACE" -o yaml | yq 'del(."trento-web".adminUser)'
} &>>"$OUTPUT"

collect_kubernetes_state() {
	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) get nodes -o wide -n $NAMESPACE"
	kubectl get nodes -o wide -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) get pods -n $NAMESPACE"
	kubectl get pods -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) logs deploy/$RELEASE_NAME-wanda -c init -n $NAMESPACE"
	kubectl logs deploy/"$RELEASE_NAME"-wanda -c init -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) logs deploy/$RELEASE_NAME-wanda -n $NAMESPACE"
	kubectl logs deploy/"$RELEASE_NAME"-wanda -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) logs deploy/$RELEASE_NAME-web -c init -n $NAMESPACE"
	kubectl logs deploy/"$RELEASE_NAME"-web -c init -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) logs deploy/$RELEASE_NAME-web -n $NAMESPACE"
	kubectl logs deploy/"$RELEASE_NAME"-web -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) describe deployments -n $NAMESPACE"
	kubectl describe deployments -n "$NAMESPACE"

	# PostgreSQL, RabbitMQ, Prometheus and the MCP server are optional in the chart
	for component in sts/"$RELEASE_NAME"-postgresql sts/"$RELEASE_NAME"-rabbitmq \
		deploy/"$RELEASE_NAME"-prometheus-server deploy/"$RELEASE_NAME"-mcp-server; do
		echo "#==[ Command ]======================================#"
		echo "# $(command -v kubectl) logs $component -n $NAMESPACE"
		kubectl logs "$component" -n "$NAMESPACE" || true
	done

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) describe pods -n $NAMESPACE"
	kubectl describe pods -n "$NAMESPACE"

	echo "#==[ Command ]======================================#"
	echo "# $(command -v kubectl) get events -n $NAMESPACE"
	kubectl get events -n "$NAMESPACE"

	if [ "$COLLECT_CRICTL" != "false" ]; then
		echo "#==[ Command ]======================================#"
		echo "# $(command -v crictl) images"
		crictl images
	fi
} &>>"$OUTPUT"

collect_all() {
	collect_base_system || echo "Error $? during 'base' collection" >>"$OUTPUT"
	collect_kubernetes_state || echo "Error $? during 'kubernetes' collection" >>"$OUTPUT"
}

check_release() {
	local helm_error message
	helm_error=$(helm status "$RELEASE_NAME" -n "$NAMESPACE" 2>&1 >/dev/null) && return 0
	message="helm status $RELEASE_NAME -n $NAMESPACE failed: ${helm_error//$'\n'/ }. If Trento Server uses another release or namespace, set TRENTO_CHART_RELEASE_NAME and TRENTO_K8S_NAMESPACE, or use -r and -n."
	echo "$message"
	[[ "$OUTPUT" == /dev/stdout ]] || echo "$message" >&3
	return 1
}

generate_output() {
	# check_release runs inside a section that writes to the report, fd 3 keeps the terminal
	exec 3>&2

	if [[ " ${arr[*]} " =~ "all" ]]; then
		collect_all
	else
		if [[ " ${arr[*]} " =~ "base" ]]; then
			collect_base_system
		fi

		if [[ " ${arr[*]} " =~ "kubernetes" ]]; then
			collect_kubernetes_state
		fi
	fi

	if [[ -n "$COMPRESS" ]]; then
		echo "COMPRESSING OUTPUT"
		tar -czf "$OUTPUT.tar.gz" "$OUTPUT"
		rm -f "$OUTPUT"
	fi
}

usage() {
	cat <<-EOF
		    Usage: $0 options

		    Run Trento Server supportconfig script

		    Options:
		        -o, --output        Output type. Options: stdout|file|file-tgz
		        -c, --collect       Collection options: base|kubernetes|all
		        -r, --release-name  Release name to use for the chart installation. Default value: "trento-server".
		                            Can also be set with the TRENTO_CHART_RELEASE_NAME environment variable.
		        -n, --namespace     Kubernetes namespace used when installing the chart. Default value: "trento".
		                            Can also be set with the TRENTO_K8S_NAMESPACE environment variable.
		        -h, --help

		    Example:
		        $0 --output stdout --collect all

	EOF
}

cmdline() {
	# abort if we have less than 2 arguments
	if [[ $# -lt 2 ]]; then
		usage
		exit 1
	fi

	check_deps

	local arg=

	for arg; do
		local delim=""
		case "$arg" in
		--help) args="${args}-h " ;;
		--output) args="${args}-o " ;;
		--collect) args="${args}-c " ;;
		--release-name) args="${args}-r " ;;
		--namespace) args="${args}-n " ;;

		*)
			[[ "${arg:0:1}" == "-" ]] || delim="\""
			args="${args}${delim}${arg}${delim} "
			;;
		esac
	done

	eval set -- "$args"

	while getopts "ho:c:r:n:" OPTION; do
		case $OPTION in
		h)
			usage
			exit 0
			;;

		o)
			OUTPUT_OPT="${OPTARG}"
			if [[ ${OUTPUT_OPT} != "stdout" && ${OUTPUT_OPT} != "file" && ${OUTPUT_OPT} != "file-tgz" ]]; then
				echo "Invalid output type: $OUTPUT_OPT"
				usage
				exit 1
			fi

			if [ "${OUTPUT_OPT}" = "stdout" ]; then
				OUTPUT="/dev/stdout"
			elif [ "${OUTPUT_OPT}" = "file-tgz" ]; then
				OUTPUT="$(date +%Y-%m-%d_%H%M)_support.txt"
				COMPRESS=true
			else
				OUTPUT="$(date +%Y-%m-%d_%H%M)_support.txt"
			fi
			;;

		c)
			COLLECT=$OPTARG
			IFS=, read -r -a arr <<<"${COLLECT}"
			for key in "${!arr[@]}"; do
				if [[ -z "${VALID_FACILITIES[${arr[$key]}]}" ]]; then
					printf '%s: unsupported facility\n' "${arr[$key]}"
					usage
					exit 1
				fi
			done
			;;

		r)
			RELEASE_NAME=$OPTARG
			;;

		n)
			NAMESPACE=$OPTARG
			;;

		*)
			usage
			exit 0
			;;
		esac
	done

	return 0
}

check_deps() {
	if ! command -v jq >/dev/null 2>&1; then
		echo "error: jq is required and not installed"
		exit 1
	fi
	if ! command -v yq >/dev/null 2>&1; then
		echo "error: yq is required and not installed"
		exit 1
	fi
	if ! command -v helm >/dev/null 2>&1; then
		echo "error: helm is required and not installed"
		exit 1
	fi
	if ! command -v kubectl >/dev/null 2>&1; then
		echo "error: kubectl is required and not installed"
		exit 1
	fi
	if ! command -v crictl >/dev/null 2>&1; then
		COLLECT_CRICTL=false
	fi
	if ! command -v k3s >/dev/null 2>&1; then
		COLLECT_K3S=false
	fi
}

cmdline "${ARGS[@]}"
generate_output
