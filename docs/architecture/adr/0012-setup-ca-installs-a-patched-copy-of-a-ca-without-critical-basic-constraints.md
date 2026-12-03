# ADR-0012: setup-ca installs a patched copy of a CA without critical Basic Constraints

```{decision} setup-ca installs a patched copy of a CA without critical Basic Constraints
:id: ADR-0012
:status: Accepted
```

**Status**: Accepted
**Date**: 2026-12-02
**Related**: [SC-066a](../../backlog/sc-066a.md), [ADR 0002](0002-wsl-manager-changes-only-what-it-marked.md), [ADR 0006](0006-containers-get-proxy-by-port-forward-and-ca-at-own-path.md)

## Context

Python 3.13 and later check certificates with `VERIFY_X509_STRICT`. The check refuses a CA whose Basic Constraints extension is not marked critical. The CA of the TLS-inspecting proxy that `setup-ca` installs is one such CA. On Debian 13, the `get_url` module of the dev-stack role failed for this reason, and every other Python tool failed the same way. Python 3.12 (Ubuntu 24.04) does not make the check.

The proxy's operator can fix the CA, and a new CA that marks Basic Constraints critical is on its way. Until it signs, the distribution has to work.

In our runs, OpenSSL, apt and git accepted the copy as a trust anchor. A CA in the trust store is trusted for its name and its public key. A copy of the CA with the same name, key and key ID, but with Basic Constraints marked critical, therefore verifies the same chains and passes the strict check.

## Decision

- Let `setup-ca.sh` decide for each certificate it installs, before it writes `/usr/local/share/ca-certificates/wsl-manager-<thumbprint>.crt`.
- Write a patched copy for a CA with `CA:TRUE` whose Basic Constraints is not critical. Build it with `openssl x509 -in <original> -key <throwaway key> -force_pubkey <original's public key> -clrext -extfile <extensions> -days <whole days left>`.
- Give the copy the subject, the public key and the Subject Key Identifier of the original. Mark Basic Constraints critical, with the original's path length. Mark keyUsage critical, with keyCertSign and cRLSign. Give the copy no Authority Key Identifier.
- Sign the copy with a throwaway key of the original's key type: RSA for an RSA CA, EC P-256 for an EC CA.
- Make the copy valid for the whole days the original has left, so it never outlives the original.
- Check the copy before it is written: the subject and the Subject Key Identifier equal the original's, and `openssl verify -x509_strict` accepts the copy as its own trust anchor.
- Write the original unchanged, with a warning on stderr that names the thumbprint and the reason, when the CA has a restriction a copy would drop, when its key is neither RSA nor EC, when less than one whole day is left, or when a check of the copy fails. The restrictions are name constraints, extended key usage, certificate policies, policy constraints, inhibitAnyPolicy, and a keyUsage without keyCertSign.
- Write the original unchanged, without a warning, for a CA with critical Basic Constraints and for a certificate that is not a CA.
- Report `Unchanged` and keep the file when it already holds a copy of the same CA: same subject, same public key, Basic Constraints critical.
- Let `update-ca-certificates` put the managed files into the system bundle and the hashed folder, as before. Add no second bundle.
- Keep the original of every installed certificate, patched or not, in `/usr/local/share/wsl-manager/originals/<thumbprint>.crt`. Write it before the patch decision, with the same `Unchanged`/`Installed` check as the managed file.
- After every install, write `/usr/local/share/wsl-manager/ca-originals.crt` from the originals whose managed file exists. Delete an original whose managed file is gone. Let `--remove` delete the originals and the file, and check that they are gone.
- Point `NODE_EXTRA_CA_CERTS` at the originals file: in `/etc/profile.d/wsl-manager-proxy.sh` of `setup-proxy` when the file is readable at login, else at the system bundle; in the Podman drop-in through a read-only mount at `/etc/wsl-manager/ca-originals.crt`. Keep `SSL_CERT_FILE`, `REQUESTS_CA_BUNDLE` and `PIP_CERT` on the bundle.
- Remove the workaround when the proxy's CA marks Basic Constraints critical: `setup-ca` then installs the CA unchanged, without a code change.

## Alternatives considered

- **Turn the strict check off.** Python offers a way to clear the flag, but it needs a change in every tool, and it weakens every TLS check of the tool, not only the one for the proxy's CA. It was rejected.
- **Download with curl in the role.** The one failing download of the role would work. Every other Python tool, such as pip, uv and the user's own scripts, would stay broken. It was rejected because it fixes a symptom in one place.
- **A second bundle for OpenSSL tools.** The first implementation kept the system bundle unchanged and built `/etc/ssl/certs/ca-certificates-strict.crt` with the copies, through an `update-ca-certificates` hook, and pointed `SSL_CERT_FILE` and the other TLS variables at it from `/etc/profile.d`. The reason was that apt seemed to reject the copy. The closed loop then showed that the failure came from an Authority Key Identifier of the throwaway key, and that apt and git accept the copy without one: in the runs on Debian 13 (OpenSSL 3.5) and Ubuntu 24.04 (OpenSSL 3.0, apt and git with GnuTLS), git and apt verified a server of the test CA with the copy as their only trust anchor. The second bundle needed a hook, an exports file, a zshenv line, a change to `setup-proxy` and a migration for distributions set up before. One bundle needs none of these. It was dropped.
- **Keep the copy and the original side by side in the bundle.** It was rejected because OpenSSL picks the original, which fails the strict check, so the copy would have no effect.
- **Copy the restrictions (name constraints, extended key usage, policies, keyUsage) into the copy.** It was rejected as more mechanism than the gap needs: such a CA is rare, and a warning shows the cost.
- **Always sign with an EC P-256 key.** This was the first form of the copy, tested only with EC test CAs. With the proxy's RSA CA, apt on Debian 13 and `openssl s_client` rejected the chain through the proxy ("unable to get issuer certificate"), and `openssl verify -x509_strict` did not accept the copy as its own trust anchor. A copy signed with a throwaway RSA key passed all three. The likely cause is that OpenSSL counts a certificate as self-signed only when its signature algorithm fits its own public key. Python 3.13 accepted the EC-signed copy, probably because its default context also turns on partial-chain verification, so Python alone did not show the problem. The throwaway key therefore takes the original's key type, and the check of the copy runs `openssl verify -x509_strict`.

## Consequences

- Every TLS client of the distribution trusts the proxy's CA through a certificate that the CA's owner did not issue. Its signature is not valid, and only the rule that a trust anchor's signature is not verified makes it work. A client that checks the signature of a trust anchor rejects the copy. OpenSSL 3.0 and 3.5 (Python, curl, apt on Debian 13) and GnuTLS (git, apt on Ubuntu 24.04) accepted it. Claude Code is such a client: it checks the self-signature of every self-named certificate in `NODE_EXTRA_CA_CERTS`, drops the copy and fails with `SELF_SIGNED_CERT_IN_CHAIN`. Node adds `NODE_EXTRA_CA_CERTS` to its own built-in roots and does not make Python's strict check, so it gets the originals file instead of the bundle. That is why `setup-ca` keeps the originals next to the copies.
- The Podman containers get the copy through the system bundle, which the drop-in of [ADR 0006](0006-containers-get-proxy-by-port-forward-and-ca-at-own-path.md) mounts.
- A CA with one of the restrictions listed in the Decision keeps failing the strict check. The warning of `setup-ca` names it on every run.
- The copy never outlives the original, and the expiry prune of `setup-ca` removes it with the original's end.
- A distribution whose managed file holds the original gets the copy on the next `setup-ca` run, without a migration step.
- The workaround ends with the proxy's old CA. In the distribution, the managed file holds the copy and always shows critical Basic Constraints, so the check reads the original in the Windows certificate store: `docs/wsl-manager.md` names the command.

[← Back to Architecture](../README.md)
