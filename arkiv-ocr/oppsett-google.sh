#!/bin/bash
# Gir arkivleseren på MacBooken lesetilgang hos Google, uten nøkkel eller passord (Tor 27.12.2026). Kjøres av Tor i Google Cloud Shell.
#
# Lager ett eget prosjekt med én robotkonto. Kontoen får ingen roller i Google Cloud og ser ingenting i Disk før Tor selv legger den til
# på de to diskene som Leser. Bare workflowen arkiv-ocr.yml på main i dette repoet, på Tors egen maskin, slipper til – og bare en time om gangen.
# Kan kjøres på nytt uten skade. Rører ingen andre prosjekter. Krever ikke betalingskort.
# Fjerne alt igjen: slett prosjektet «Arkivleser» i Google Cloud og ta kontoen bort fra de to diskene.
set -euo pipefail
export CLOUDSDK_CORE_DISABLE_PROMPTS=1

REPO="torsparhell/kal-pdabl66y"; REPO_ID="1439429489"; EIER_ID="350173756"
FLYT="$REPO/.github/workflows/arkiv-ocr.yml@refs/heads/main"
POOL="arkiv-github"; TILBYDER="github"; KONTO="arkiv-leser"; MERKE="bruk=arkivleser"
UTSTEDER="https://token.actions.githubusercontent.com"
LAAS="assertion.repository_id == '$REPO_ID' && assertion.repository_owner_id == '$EIER_ID' && assertion.ref == 'refs/heads/main' && assertion.workflow_ref == '$FLYT' && assertion.event_name in ['schedule', 'workflow_dispatch'] && assertion.runner_environment == 'self-hosted'"
KART="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id"

si() { printf '\n%s\n' "$*"; }
stopp() { printf '\nSTOPPET: %s\nIngenting er ødelagt. Ta bilde av dette vinduet og send det i chatten.\n' "$*" >&2; exit 1; }
trap 'printf "\nSTOPPET på et uventet sted. Det går fint å kjøre samme linje en gang til. Hjelper ikke det: ta bilde av vinduet og send det i chatten.\n" >&2' ERR
# Google bruker av og til et par minutter på å oppdage det som nettopp er laget
prov() { local _; for _ in 1 2 3 4 5 6 7 8; do if "$@" >/dev/null 2>"$FEIL"; then return 0; fi; sleep "${VENT:-10}"; done; cat "$FEIL" >&2; return 1; }
FEIL=$(mktemp); trap 'rm -f "$FEIL"' EXIT

HVEM=$(gcloud config get-value account 2>/dev/null || true)
[ -n "$HVEM" ] || stopp "Du er ikke logget inn i Google Cloud."
case "$HVEM" in *@gmail.com|*@googlemail.com) stopp "Du er logget inn med en privat Gmail-konto. Bytt til kasserer-kontoen øverst til høyre og prøv igjen.";; esac
si "Logget inn som $HVEM"

# Prosjektet kjennes igjen på merket, så en ny kjøring bruker det samme
PROSJEKTER=$(gcloud projects list --filter="labels.bruk=arkivleser AND lifecycleState=ACTIVE" --format="value(projectId)")
ANTALL=$(printf '%s' "$PROSJEKTER" | grep -c . || true)
[ "$ANTALL" -le 1 ] || stopp "Det finnes $ANTALL prosjekter for arkivleseren. Det skal bare være ett."
if [ "$ANTALL" = 1 ]; then
  P="$PROSJEKTER"; si "1 av 4: Bruker prosjektet fra sist"
else
  si "1 av 4: Lager prosjektet «Arkivleser»"
  P="arkivleser-$(od -An -N4 -tx4 /dev/urandom | tr -d ' \n')"
  ORG=$(gcloud organizations list --format="value(name)" 2>/dev/null || true); ORG="${ORG##*/}"
  [ "$(printf '%s' "$ORG" | grep -c . || true)" -le 1 ] || stopp "Kontoen hører til flere organisasjoner."
  gcloud projects create "$P" --name="Arkivleser" --labels="$MERKE" ${ORG:+--organization="$ORG"} --quiet >/dev/null 2>"$FEIL" || { cat "$FEIL" >&2; stopp "Fikk ikke laget prosjektet."; }
fi
NR=$(gcloud projects describe "$P" --format="value(projectNumber)")
g() { gcloud "$@" --project="$P" --quiet; }

si "2 av 4: Slår på det som trengs (tar et par minutter)"
prov g services enable drive.googleapis.com iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com || stopp "Fikk ikke slått på tjenestene."

si "3 av 4: Lager robotkontoen"
EPOST="$KONTO@$P.iam.gserviceaccount.com"
g iam service-accounts describe "$EPOST" >/dev/null 2>&1 || prov g iam service-accounts create "$KONTO" --display-name="Arkivleser (bare lesing)" || stopp "Fikk ikke laget robotkontoen."

si "4 av 4: Låser den til arkivleseren på MacBooken"
POOLSTI=(--location=global)
STATUS=$(g iam workload-identity-pools describe "$POOL" "${POOLSTI[@]}" --format="value(state)" 2>/dev/null || true)
if [ "$STATUS" = DELETED ]; then prov g iam workload-identity-pools undelete "$POOL" "${POOLSTI[@]}" || stopp "Fikk ikke hentet tilbake låsen."
elif [ -z "$STATUS" ]; then prov g iam workload-identity-pools create "$POOL" "${POOLSTI[@]}" --display-name="Arkivleser" || stopp "Fikk ikke laget låsen."; fi
POOLSTI+=(--workload-identity-pool="$POOL")
STATUS=$(g iam workload-identity-pools providers describe "$TILBYDER" "${POOLSTI[@]}" --format="value(state)" 2>/dev/null || true)
if [ "$STATUS" = DELETED ]; then prov g iam workload-identity-pools providers undelete "$TILBYDER" "${POOLSTI[@]}" || stopp "Fikk ikke hentet tilbake låsen."; fi
GJOR=update-oidc; [ -n "$STATUS" ] || GJOR=create-oidc
prov g iam workload-identity-pools providers "$GJOR" "$TILBYDER" "${POOLSTI[@]}" --issuer-uri="$UTSTEDER" --attribute-mapping="$KART" --attribute-condition="$LAAS" || stopp "Google godtok ikke låsen."
prov g iam service-accounts add-iam-policy-binding "$EPOST" --role=roles/iam.workloadIdentityUser --condition=None \
  --member="principalSet://iam.googleapis.com/projects/$NR/locations/global/workloadIdentityPools/$POOL/attribute.repository_id/$REPO_ID" || stopp "Google ville ikke koble låsen til robotkontoen."

# Kontroll: låsen er som den skal, ingen nøkler og ingen roller i prosjektet
LAGRET=$(g iam workload-identity-pools providers describe "$TILBYDER" "${POOLSTI[@]}" --format="value(attributeCondition)")
[ "${LAGRET//[[:space:]]/}" = "${LAAS//[[:space:]]/}" ] || stopp "Låsen ble ikke lagret riktig."
[ -z "$(g iam service-accounts keys list --iam-account="$EPOST" --managed-by=user --format="value(name)")" ] || stopp "Robotkontoen har en nøkkel den ikke skal ha."
ROLLER=$(gcloud projects get-iam-policy "$P" --flatten="bindings[].members" --filter="bindings.members:$EPOST" --format="value(bindings.role)")
[ -z "$ROLLER" ] || stopp "Robotkontoen har roller den ikke skal ha."

cat <<SLUTT

FERDIG.

A) Legg denne adressen til som LESER på de to diskene (Nye Arkivet og Protokollarkivet Foreningen):

$EPOST

B) Kopier denne linja til chatten:

ARKIV projects/$NR/locations/global/workloadIdentityPools/$POOL/providers/$TILBYDER $EPOST

SLUTT
