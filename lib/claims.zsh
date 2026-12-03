zmodload zsh/datetime

typeset -g gw_claims_output=''

# The name deploys are recorded and claims are made under: git user.name, as in commits
gw_person() {
  REPLY=$(git -C "${1:-$PWD}" config user.name 2> /dev/null) || REPLY=${USER:-unknown}
}

gw_read_claims() {
  gw_claims_output=''
  gw_remote "Reading claims on $gw_gateway" claim list "$@" || return 1
  gw_claims_output=$gw_remote_output
}

gw_claim_age() {
  REPLY=''
  [[ $1 == <-> ]] || return 0
  local -i seconds=$(( EPOCHSECONDS - $1 ))
  (( seconds >= 0 )) || seconds=0
  gw_duration_label $seconds
  REPLY="$REPLY ago"
}

# Describes one claim line: service, name, since, message
gw_claim_warning() {
  local -a fields=("${(@ps:\t:)1}")
  gw_claim_age "${fields[3]:-}"
  REPLY="${fields[1]} is claimed by ${fields[2]}${REPLY:+ $REPLY}${fields[4]:+: ${fields[4]}}"
}

# One line per claim, grouping the services someone claimed together
gw_print_claims() {
  local me line key who
  local -a fields order=()
  local -A services=()
  [[ -n $gw_claims_output ]] || return 0
  gw_person
  me=$REPLY
  for line in "${(@f)gw_claims_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    key="${fields[2]}"$'\t'"${fields[3]:-}"$'\t'"${fields[4]:-}"
    (( ${+services[$key]} )) || order+=("$key")
    services[$key]+="${services[$key]:+, }${fields[1]}"
  done
  for key in "${order[@]}"; do
    fields=("${(@ps:\t:)key}")
    gw_claim_age "${fields[2]}"
    if [[ ${fields[1]} == "$me" ]]; then
      who="${E[muted]}You claimed"
    else
      who="${E[caution]}${fields[1]} claimed"
    fi
    print -u2 -r -- "${I[claim]:+${I[claim]} }$who ${services[$key]}${REPLY:+ $REPLY}${fields[3]:+: ${fields[3]}}${E[reset]}"
  done
}

gw_can_ask() {
  [[ -t 0 && -t 2 ]]
}

# Asks a yes/no question; an empty answer takes the default, y or n
gw_ask_yes() {
  local question=$1 default=$2 answer=''
  print -u2 -n -r -- "${E[bold]}$question${E[reset]} "
  read -r answer || answer=''
  [[ -n $answer ]] || answer=$default
  [[ $answer == [yY]* ]]
}

gw_ask_text() {
  print -u2 -n -r -- "${E[bold]}$1${E[reset]} "
  REPLY=''
  read -r REPLY || REPLY=''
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
