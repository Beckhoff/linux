#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (C) Beckhoff Automation GmbH & Co. KG

# Write the kernel's regdb certificates as concatenated DER to <out>.
# The .hex files are C array bytes ("0x30, 0x82, ...").
kernel_certs_to_der() {
	local _out="${1}"

	cat "${0%/*}/net/wireless/certs/"*.hex \
		| grep --only-matching '0x[[:xdigit:]]\{2\}' \
		| cut --characters=3- \
		| xxd --plain --revert \
			> "${_out}"
}

# Print issuer and serial number of the key that signed <sig>.
print_issuer() {
	openssl cms --cmsout --in="${1}" --inform=DER --print \
		| grep --after-context=2 'issuerAndSerialNumber'
}

# Print the subject of the certificate in <certs> that signed <db>.
# Fail if none of them did.
signer_of() {
	local _db="${1}"
	local _sig="${2}"
	local _certs="${3}"
	local _signer

	# --nointern: only accept signers from <certs>.
	# --noverify: no CA chain, the kernel trusts these keys directly.
	if ! _signer="$(openssl cms \
		--binary \
		--certfile="${_certs}" \
		--content="${_db}" \
		--in="${_sig}" \
		--inform=DER \
		--nointern \
		--noverify \
		--out=/dev/null \
		--signer=/dev/stdout \
		--verify)"; then
		return 1
	fi
	printf '%s\n' "${_signer}" | openssl x509 --noout --subject
}

set -e
set -u

. "$(shlib.sh get-path)/log.sh"

eval "$(cleanup init)"

readonly fw_dir="/usr/lib/firmware"

certs="$(mktemp)"
readonly certs
"${CLEANUP}/add" --id="certs" "rm --force '${certs}'"

kernel_certs_to_der "${certs}"

ret=0
for sig in "${fw_dir}/regulatory.db.p7s-"*; do
	db="${fw_dir}/regulatory.db-${sig##*.p7s-}"
	if subject="$(signer_of "${db}" "${sig}" "${certs}")"; then
		logmsg 'OK: %s signed by %s\n' "${db}" "${subject}"
	else
		logerr '%s is not signed by any kernel certificate\n' "${db}"
		if ! print_issuer "${sig}" >&2; then
			logwarn 'Could not read the signer from %s\n' "${sig}"
		fi
		ret=1
	fi
done
exit "${ret}"
