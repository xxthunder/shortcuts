#!/bin/bash

# setup-ca.sh
# Installs or removes the corporate root CA certificates that wsl-manager manages
# Target: /usr/local/share/ca-certificates/wsl-manager-<thumbprint>.crt, then update-ca-certificates
# Also: /etc/containers/containers.conf.d/wsl-manager-ca.conf, which gives every Podman container the bundle
# A CA with Basic Constraints CA:TRUE that is not critical fails OpenSSL's strict check (X509_STRICT, on by
# default since Python 3.13), as the CA of a TLS-inspecting proxy often does. For such a CA the target holds a
# patched copy instead of the original: the same subject, public key and Subject Key Identifier, with Basic
# Constraints critical. The copy's self-signature is not valid; TLS clients do not check the signature of a
# trust anchor. The original stays, with a warning on stderr, when the copy would widen the CA's trust (name
# constraints, extended key usage, certificate policies, policy constraints, inhibitAnyPolicy, a keyUsage
# without keyCertSign), when its key is neither RSA nor EC, or when less than one whole day is left (SC-066a).
# The original of every installed certificate stays in /usr/local/share/wsl-manager/originals/<thumbprint>.crt,
# and /usr/local/share/wsl-manager/ca-originals.crt concatenates them for NODE_EXTRA_CA_CERTS: Claude Code
# checks the self-signature of each CA there and drops a patched copy; Node adds the file to its own roots,
# so the originals are enough. A managed file without an original (installed before) goes in as it is (SC-066a).
# Install adds the given certificates and keeps the other managed ones. Every run deletes managed
# certificates that have expired, and the originals of the managed certificates that are gone.
# --remove deletes all managed ones, the originals and the originals file.
# Files not named wsl-manager-*.crt are never touched.
# This script is idempotent - safe to run multiple times.
# Exit Codes:
# 0: Success
# 1: Prereq failure
# 2: Configuration failure
# 3: Verification failure
# 4: Argument error

USAGE="Usage: $0 --cert=<thumbprint>:<base64-der> [--cert=<thumbprint>:<base64-der> ...]
       $0 --remove"

CA_DIR="/usr/local/share/ca-certificates"
BUNDLE="/etc/ssl/certs/ca-certificates.crt"
# Full path: /usr/sbin is not on a non-root user's PATH on Debian
UPDATE_CA="/usr/sbin/update-ca-certificates"
PREFIX="wsl-manager-"
# Podman drop-in: mounts the bundle into every container and points tools at it (SC-079).
# The mount sits at a path of its own: over the image's own bundle it would break update-ca-certificates.
CONTAINER_BUNDLE="/etc/wsl-manager/ca-certificates.crt"
# The originals for NODE_EXTRA_CA_CERTS, on the host and in every Podman container (SC-066a)
ORIGINALS_DIR="/usr/local/share/wsl-manager/originals"
ORIGINALS_FILE="/usr/local/share/wsl-manager/ca-originals.crt"
CONTAINER_ORIGINALS="/etc/wsl-manager/ca-originals.crt"
PODMAN_CA_DROPIN="/etc/containers/containers.conf.d/wsl-manager-ca.conf"

# 1. Argument parsing

REMOVE_MODE=false
CERTS=()

for i in "$@"; do
  case $i in
    --cert=*)
      CERTS+=("${i#*=}")
      ;;
    --remove)
      REMOVE_MODE=true
      ;;
    *)
      echo "Error: Unknown argument: $i" >&2
      echo "$USAGE" >&2
      exit 4
      ;;
  esac
done

if [ "$REMOVE_MODE" = true ] && [ ${#CERTS[@]} -gt 0 ]; then
    echo "Error: --remove takes no --cert arguments." >&2
    echo "$USAGE" >&2
    exit 4
fi
if [ "$REMOVE_MODE" = false ] && [ ${#CERTS[@]} -eq 0 ]; then
    echo "Error: At least one --cert argument is required." >&2
    echo "$USAGE" >&2
    exit 4
fi

for entry in "${CERTS[@]}"; do
    thumbprint="${entry%%:*}"
    der_base64="${entry#*:}"
    if [[ "$entry" != *:* ]] || ! [[ "$thumbprint" =~ ^[0-9A-F]{40}$ ]] || ! [[ "$der_base64" =~ ^[A-Za-z0-9+/]+=*$ ]]; then
        echo "Error: Malformed --cert argument (expected <40 hex digits>:<base64>)." >&2
        echo "$USAGE" >&2
        exit 4
    fi
done

log_info() {
    echo -e "\033[0;32m[INFO] $1\033[0m"
}

log_error() {
    echo -e "\033[0;31m[ERROR] $1\033[0m" >&2
}

# 2. Prerequisites

if [ ! -x "$UPDATE_CA" ]; then
    log_error "$UPDATE_CA not found. Install the ca-certificates package first."
    exit 1
fi

if ! command -v openssl >/dev/null 2>&1; then
    log_error "openssl not found. It comes with the ca-certificates package."
    exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
elif command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
else
    log_error "sudo is required when not running as root."
    exit 1
fi

pem_from_base64() {
    echo "-----BEGIN CERTIFICATE-----"
    echo "$1" | fold -w 64
    echo "-----END CERTIFICATE-----"
}

# The bundle concatenates PEM files; with line breaks removed, a certificate's
# base64 body appears as one contiguous string.
bundle_contains() {
    tr -d '\n' < "$BUNDLE" | grep -qF "$1"
}

# update-ca-certificates warns on every run (a bundle that holds more than one certificate,
# duplicates of a CA installed another way); the warnings mean nothing to a user, so its output
# is shown only when it fails.
run_update_ca() {
    local output
    if ! output=$($SUDO "$UPDATE_CA" 2>&1); then
        log_error "update-ca-certificates failed:"
        echo "$output" >&2
        return 1
    fi
}

# A managed certificate that fails -checkend 0 has expired (or is unreadable); either way it is ours
prune_expired() {
    local existing
    for existing in "$CA_DIR/${PREFIX}"*.crt; do
        [ -e "$existing" ] || continue
        if ! openssl x509 -checkend 0 -noout -in "$existing" >/dev/null 2>&1; then
            $SUDO rm -f "$existing" || return 1
            log_info "Removed expired: $existing"
        fi
    done
}

write_podman_dropin() {
    $SUDO mkdir -p "$(dirname "$PODMAN_CA_DROPIN")" || return 1
    $SUDO tee "$PODMAN_CA_DROPIN" >/dev/null <<EOF || return 1
# Managed by wsl-manager (SC-079). Regenerated by setup-ca; do not edit.
[containers]
volumes = ["$BUNDLE:$CONTAINER_BUNDLE:ro", "$ORIGINALS_FILE:$CONTAINER_ORIGINALS:ro", {append=true}]
env = ["SSL_CERT_FILE=$CONTAINER_BUNDLE", "REQUESTS_CA_BUNDLE=$CONTAINER_BUNDLE", "NODE_EXTRA_CA_CERTS=$CONTAINER_ORIGINALS", "PIP_CERT=$CONTAINER_BUNDLE", {append=true}]
EOF
    $SUDO chmod 644 "$PODMAN_CA_DROPIN" || return 1
    log_info "Podman CA drop-in written: $PODMAN_CA_DROPIN"
}

# The subject in one line, UTF-8; read from -text, which prints it as "Subject: ..."
subject_of() {
    openssl x509 -noout -text -nameopt esc_2253,esc_ctrl,utf8,sep_comma_plus,sname -in "$1" |
        sed -n 's/^[[:space:]]*Subject: //p'
}

# The Subject Key Identifier in hex with colons; empty when the certificate has none
ski_of() {
    openssl x509 -noout -ext subjectKeyIdentifier -in "$1" 2>/dev/null | sed -n '2s/^[[:space:]]*//p'
}

pubkey_of() {
    openssl x509 -noout -pubkey -in "$1"
}

# The algorithm of the public key as OpenSSL names it: rsaEncryption, id-ecPublicKey, ...
key_type_of() {
    openssl x509 -noout -text -in "$1" | sed -n 's/^[[:space:]]*Public Key Algorithm: //p' | head -n 1
}

# Whole days until the certificate ends, rounded down: the copy must not outlive the original
days_left() {
    local end_date
    end_date="$(openssl x509 -noout -enddate -in "$1" | sed 's/^notAfter=//')" || return 1
    echo $(( ($(date -d "$end_date" +%s) - $(date +%s)) / 86400 ))
}

# Decides whether the CA in $1 gets a patched copy. Returns 0 for a copy. Returns 1 for the original;
# then PATCH_REASON says why a non-critical CA stays unpatched, or is empty when no warning is due
# (Basic Constraints already critical, or not a CA).
patch_decision() {
    local original="$1" constraints extension restrictions="" key_usage days
    PATCH_REASON=""
    constraints="$(openssl x509 -noout -ext basicConstraints -in "$original" 2>/dev/null)"
    case "$constraints" in
        *critical*) return 1 ;;
        *CA:TRUE*) ;;
        *) return 1 ;;
    esac
    # A copy would drop these constraints and widen the CA's trust, so the original stays
    for extension in nameConstraints extendedKeyUsage policyConstraints certificatePolicies inhibitAnyPolicy; do
        if [ -n "$(openssl x509 -noout -ext "$extension" -in "$original" 2>/dev/null)" ]; then
            restrictions="${restrictions:+$restrictions, }$extension"
        fi
    done
    # OpenSSL rejects an issuer whose keyUsage lacks keyCertSign; the copy would have it, so the original stays
    key_usage="$(openssl x509 -noout -ext keyUsage -in "$original" 2>/dev/null)"
    if [ -n "$key_usage" ] && [[ "$key_usage" != *"Certificate Sign"* ]]; then
        restrictions="${restrictions:+$restrictions, }Key Usage without keyCertSign"
    fi
    if [ -n "$restrictions" ]; then
        PATCH_REASON="restrictions a copy would drop ($restrictions)"
        return 1
    fi
    case "$(key_type_of "$original")" in
        rsaEncryption|id-ecPublicKey) ;;
        *)
            PATCH_REASON="a key type other than RSA or EC"
            return 1
            ;;
    esac
    days="$(days_left "$original")" || days=0
    if ! [ "$days" -gt 0 ]; then
        PATCH_REASON="less than one whole day left"
        return 1
    fi
    return 0
}

# True when $1 already holds a patched copy of $2: the same subject and public key, Basic Constraints critical
is_patched_copy() {
    local existing="$1" original="$2"
    [ -f "$existing" ] || return 1
    [ "$(subject_of "$existing" 2>/dev/null)" = "$(subject_of "$original")" ] || return 1
    [ "$(pubkey_of "$existing" 2>/dev/null)" = "$(pubkey_of "$original")" ] || return 1
    [[ "$(openssl x509 -noout -ext basicConstraints -in "$existing" 2>/dev/null)" == *critical* ]]
}

# Writes the copy of certificate $1 with critical Basic Constraints to $2: the original signed again with a
# throwaway key, its public key kept, its extensions replaced. Returns 1, with PATCH_REASON set, on failure.
build_copy() {
    local original="$1" copy="$2" constraints pathlen ski days
    constraints="$(openssl x509 -noout -ext basicConstraints -in "$original")"
    pathlen="$(printf '%s\n' "$constraints" | sed -n 's/.*pathlen:\([0-9]*\).*/\1/p')"
    ski="$(ski_of "$original")"
    days="$(days_left "$original")" || days=0
    {
        echo "basicConstraints=critical,CA:TRUE${pathlen:+,pathlen:$pathlen}"
        echo "keyUsage=critical,keyCertSign,cRLSign"
        echo "subjectKeyIdentifier=${ski:-hash}"
        # OpenSSL adds an Authority Key Identifier of the throwaway key by default. It would differ from the
        # Subject Key Identifier, so the copy would not count as self-signed and the chain would fail to verify.
        echo "authorityKeyIdentifier=none"
    } > "$WORK_DIR/ext.cnf"
    pubkey_of "$original" > "$WORK_DIR/pub.pem" || {
        PATCH_REASON="openssl failed to read the public key"
        return 1
    }
    # The throwaway key has the type of the original's key. OpenSSL counts a certificate as self-signed only
    # when its signature algorithm fits its own public key; an RSA CA signed with an EC key does not end a chain.
    if [ "$(key_type_of "$original")" = rsaEncryption ]; then
        openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$WORK_DIR/key.pem" 2>/dev/null
    else
        openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$WORK_DIR/key.pem" 2>/dev/null
    fi || {
        PATCH_REASON="openssl failed to generate the throwaway key"
        return 1
    }
    # OpenSSL warns that the signature key and the public key do not match: that is the point of the copy
    if ! openssl x509 -in "$original" -key "$WORK_DIR/key.pem" -force_pubkey "$WORK_DIR/pub.pem" -clrext \
        -extfile "$WORK_DIR/ext.cnf" -days "$days" -out "$copy" 2>/dev/null; then
        PATCH_REASON="openssl failed to build the copy"
        return 1
    fi
    if [ "$(subject_of "$copy")" != "$(subject_of "$original")" ]; then
        PATCH_REASON="the subject of the copy differs from the original"
        return 1
    fi
    if [ "$(ski_of "$copy")" != "$ski" ] && [ -n "$ski" ]; then
        PATCH_REASON="the Subject Key Identifier of the copy differs from the original"
        return 1
    fi
    # The copy must end a chain on its own under the strict check, as the trust anchor it replaces
    if ! openssl verify -x509_strict -no-CApath -CAfile "$copy" "$copy" >/dev/null 2>&1; then
        PATCH_REASON="the copy fails openssl verify -x509_strict as its own trust anchor"
        return 1
    fi
}

warn_not_patched() {
    local thumbprint="$1" reason="$2"
    echo -e "\033[0;33m[WARNING] CA ${thumbprint}: ${reason}: not patched, so tools with OpenSSL's strict check (Python 3.13+) reject it\033[0m" >&2
}

# Writes $2 to the managed file $1, unless it already holds the same content
write_managed() {
    local file="$1" source="$2"
    if [ -f "$file" ] && cmp -s "$file" "$source"; then
        log_info "Unchanged: $file"
        return 0
    fi
    $SUDO install -m 644 "$source" "$file" || return 1
    log_info "Installed: $file"
}

# Deletes the originals whose managed file is gone, then rewrites the originals file: for each managed file
# its original, or the managed file itself when it has none (installed before SC-066a)
rebuild_originals() {
    local original managed
    for original in "$ORIGINALS_DIR"/*.crt; do
        [ -e "$original" ] || continue
        [ -e "$CA_DIR/${PREFIX}${original##*/}" ] && continue
        $SUDO rm -f "$original" || return 1
        log_info "Removed original: $original"
    done
    : > "$WORK_DIR/ca-originals.crt"
    for managed in "$CA_DIR"/${PREFIX}*.crt; do
        [ -e "$managed" ] || continue
        original="$ORIGINALS_DIR/${managed##*/"$PREFIX"}"
        if [ -e "$original" ]; then
            cat "$original" >> "$WORK_DIR/ca-originals.crt" || return 1
        else
            cat "$managed" >> "$WORK_DIR/ca-originals.crt" || return 1
        fi
    done
    write_managed "$ORIGINALS_FILE" "$WORK_DIR/ca-originals.crt" || return 1
}

install_certs() {
    local entry thumbprint file original
    $SUDO mkdir -p "$CA_DIR" "$ORIGINALS_DIR" || return 1
    prune_expired || return 1
    for entry in "${CERTS[@]}"; do
        thumbprint="${entry%%:*}"
        file="$CA_DIR/${PREFIX}${thumbprint}.crt"
        original="$WORK_DIR/original.pem"
        pem_from_base64 "${entry#*:}" > "$original" || return 1
        write_managed "$ORIGINALS_DIR/${thumbprint}.crt" "$original" || return 1
        if patch_decision "$original"; then
            if is_patched_copy "$file" "$original"; then
                log_info "Unchanged: $file"
                INSTALLED+=("$file")
                continue
            fi
            if build_copy "$original" "$WORK_DIR/copy.pem"; then
                write_managed "$file" "$WORK_DIR/copy.pem" || return 1
                INSTALLED+=("$file")
                continue
            fi
        fi
        [ -z "$PATCH_REASON" ] || warn_not_patched "$thumbprint" "$PATCH_REASON"
        write_managed "$file" "$original" || return 1
        INSTALLED+=("$file")
    done
    run_update_ca || return 1
    rebuild_originals || return 1
    write_podman_dropin || return 1
}

remove_certs() {
    local existing
    for existing in "$CA_DIR/${PREFIX}"*.crt; do
        [ -e "$existing" ] || continue
        $SUDO rm -f "$existing" || return 1
        log_info "Removed: $existing"
    done
    if [ -e "$PODMAN_CA_DROPIN" ]; then
        $SUDO rm -f "$PODMAN_CA_DROPIN" || return 1
        log_info "Removed: $PODMAN_CA_DROPIN"
    else
        log_info "No Podman CA drop-in found (already clean)"
    fi
    $SUDO rm -rf "$ORIGINALS_DIR" || return 1
    $SUDO rm -f "$ORIGINALS_FILE" || return 1
    [ ! -d "${ORIGINALS_DIR%/*}" ] || $SUDO rmdir --ignore-fail-on-non-empty "${ORIGINALS_DIR%/*}" || return 1
    log_info "Removed the originals: $ORIGINALS_DIR, $ORIGINALS_FILE"
    run_update_ca || return 1
}

# 3. Apply and verify

if [ "$REMOVE_MODE" = true ]; then
    remove_certs || { log_error "Failed to remove the managed CA certificates"; exit 2; }
    if compgen -G "$CA_DIR/${PREFIX}*.crt" >/dev/null; then
        log_error "Managed CA certificates are still present in $CA_DIR"
        exit 3
    fi
    if [ -e "$PODMAN_CA_DROPIN" ]; then
        log_error "Podman CA drop-in is still present: $PODMAN_CA_DROPIN"
        exit 3
    fi
    if [ -e "$ORIGINALS_DIR" ] || [ -e "$ORIGINALS_FILE" ]; then
        log_error "The originals are still present: $ORIGINALS_DIR, $ORIGINALS_FILE"
        exit 3
    fi
    log_info "Managed CA certificates removed."
    exit 0
fi

WORK_DIR="$(mktemp -d)" || { log_error "mktemp failed"; exit 2; }
trap 'rm -rf "$WORK_DIR"' EXIT
INSTALLED=()
install_certs || { log_error "Failed to install the CA certificates"; exit 2; }
# The bundle holds what the managed file holds: the patched copy or the original
for file in "${INSTALLED[@]}"; do
    bundle_contains "$(sed '/-----/d' "$file" | tr -d '\n')" || { log_error "Certificate $file is missing from $BUNDLE"; exit 3; }
done
[ -f "$PODMAN_CA_DROPIN" ] || { log_error "Podman CA drop-in is missing: $PODMAN_CA_DROPIN"; exit 3; }
[ -s "$ORIGINALS_FILE" ] || { log_error "The originals file is missing or empty: $ORIGINALS_FILE"; exit 3; }
log_info "CA certificates installed: ${#CERTS[@]}"
exit 0
