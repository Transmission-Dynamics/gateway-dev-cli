zmodload zsh/datetime

typeset -g gw_claims_output=''

# The name deploys are recorded and claims are made under: the global git user.name, the same in every folder
gw_person() {
  REPLY=$(git config --global user.name 2> /dev/null) || REPLY=''
  [[ -n $REPLY ]] || REPLY=${USER:-unknown}
}

# Claim lines: service, name, since, message, until; the Mac clock drops expired ones, as the gateway's can be wrong
gw_read_claims() {
  local line
  local -a fields kept=()
  gw_claims_output=''
  gw_remote "Reading claims on $gw_gateway" claim list "$@" || return 1
  for line in "${(@f)gw_remote_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    [[ ${fields[5]:-} != <-> ]] || (( fields[5] > EPOCHSECONDS )) || continue
    kept+=("$line")
  done
  gw_claims_output=${(F)kept}
}

gw_claim_age() {
  REPLY=''
  [[ $1 == <-> ]] || return 0
  local -i seconds=$(( EPOCHSECONDS - $1 ))
  (( seconds >= 0 )) || seconds=0
  gw_duration_label $seconds
  REPLY="$REPLY ago"
}

# Sets REPLY to ", for 1h 20m more" for an until time, or to nothing
gw_claim_left() {
  REPLY=''
  [[ $1 == <-> ]] || return 0
  gw_duration_label $(( $1 > EPOCHSECONDS ? $1 - EPOCHSECONDS : 0 ))
  REPLY=", for $REPLY more"
}

# Describes one claim line: service, name, since, message, until
gw_claim_warning() {
  local -a fields=("${(@ps:\t:)1}")
  local age
  gw_claim_age "${fields[3]:-}"
  age=$REPLY
  gw_claim_left "${fields[5]:-}"
  REPLY="${fields[1]} is claimed by ${fields[2]}${age:+ $age}$REPLY${fields[4]:+: ${fields[4]}}"
}

# Warnings for the claims in gw_claims_output that someone else holds, in gw_others_claims
typeset -ga gw_others_claims=()
gw_find_others_claims() {
  local me line
  local -a fields
  gw_others_claims=()
  gw_person
  me=$REPLY
  for line in "${(@f)gw_claims_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    [[ ${fields[2]} != "$me" ]] || continue
    gw_claim_warning "$line"
    gw_others_claims+=("$REPLY")
  done
}

# One line per claim, grouping the services someone claimed together
gw_print_claims() {
  local me line key who left
  local -a fields order=()
  local -A services=()
  [[ -n $gw_claims_output ]] || return 0
  gw_person
  me=$REPLY
  for line in "${(@f)gw_claims_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    key="${fields[2]}"$'\t'"${fields[3]:-}"$'\t'"${fields[4]:-}"$'\t'"${fields[5]:-}"
    (( ${+services[$key]} )) || order+=("$key")
    services[$key]+="${services[$key]:+, }${fields[1]}"
  done
  for key in "${order[@]}"; do
    fields=("${(@ps:\t:)key}")
    gw_claim_left "${fields[4]:-}"
    left=$REPLY
    gw_claim_age "${fields[2]}"
    if [[ ${fields[1]} == "$me" ]]; then
      who="${E[muted]}You claimed"
    else
      who="${E[caution]}${fields[1]} claimed"
    fi
    print -u2 -r -- "${I[claim]:+${I[claim]} }$who ${services[$key]}${REPLY:+ $REPLY}$left${fields[3]:+: ${fields[3]}}${E[reset]}"
  done
}

# Goes ahead over someone else's work only with --yes or a yes from a terminal
gw_confirm_over_others() {
  local question=$1 retry=$2
  if gw_has_flag --yes; then return 0; fi
  gw_can_ask ||
    gw_die_with_hint 'Someone else is using this, and there is no terminal to ask you.' 'Go ahead anyway with:' "$retry"
  gw_ask_yes "$question" n && return 0
  gw_note 'Nothing changed.'
  exit 1
}
