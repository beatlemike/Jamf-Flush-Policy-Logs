#!/bin/zsh --no-rcs

####################################################################################################
#
# Flush Policy Logs
#
####################################################################################################
#
# Description
#
#   Prompts for Jamf Pro credentials with swiftDialog, lets the user pick an enabled policy and
#   interval, then flushes that policy's logs via the Classic API so computers run the policy
#   again at next check-in
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

jamf_url="${4:-""}"                     # Jamf Pro URL (eg: https://example.jamfcloud.com)
policy_id="${5:-"1"}"                   # Default selected policy ID (eg: 123)
flush_interval="${6:-"Zero+Days"}"      # Default selected interval (eg: Zero+Days, One+Day, One+Week)

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Variable Types
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# swiftDialog
dialog_bin="/usr/local/bin/dialog"
banner_color="colour=#000080"
dialog_icon="/Library/Application Support/JAMF/Jamf.app/Contents/Resources/AppIcon.icns"

# Jamf API
jamf_token=""

# Valid Classic API flush intervals and their plain English labels (same order)
valid_intervals=("Zero+Days" "One+Day" "One+Week" "One+Month" "Three+Months" "Six+Months" "One+Year")
interval_labels=("All logs" "Logs older than 1 day" "Logs older than 1 week" "Logs older than 1 month" "Logs older than 3 months" "Logs older than 6 months" "Logs older than 1 year")

# Enabled policies (filled after login, sorted by name)
policy_ids=()
policy_names=()

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Script Info
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

script_title="Flush Policy Logs"

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="Flush Policy Logs $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Flush Policy Logs Complete" "banner"
	else
		logMe " ❌ Flush Policy Logs Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Prompts for Jamf Pro credentials and sets jamf_user and jamf_pass
showCredsDialog() {
	local dialog_output

	dialog_output=$("$dialog_bin" \
		--bannerimage "${banner_color}" \
		--bannertitle "${script_title}" \
		--message "Enter your Jamf Pro credentials" \
		--icon "$dialog_icon" \
		--textfield "Username,required" \
		--textfield "Password,secure,required" \
		--button1text "Login" \
		--button2text "Cancel" \
		--json \
		--width 550 \
		--height 340 \
		--buttonstyle center \
		--moveable 2>/dev/null)

	[[ $? -ne 0 ]] && return 1

	jamf_user=$(echo "$dialog_output" | /usr/bin/jq -r '.Username')
	jamf_pass=$(echo "$dialog_output" | /usr/bin/jq -r '.Password')
}

# Shows a loading dialog in the background and sets loading_pid
showLoadingDialog() {
	"$dialog_bin" \
		--bannerimage "${banner_color}" \
		--bannertitle "${script_title}" \
		--message "Loading enabled policies..." \
		--icon "$dialog_icon" \
		--progress \
		--button1disabled \
		--width 550 \
		--height 340 \
		--buttonstyle center \
		--moveable &>/dev/null &
	loading_pid=$!
}

# Closes the loading dialog
closeLoadingDialog() {
	[[ -n "$loading_pid" ]] && kill "$loading_pid" 2>/dev/null
	loading_pid=""
}

# Lets the user pick a policy and interval and sets policy_id, policy_name and flush_interval
showSelectDialog() {
	local dialog_output policy_index interval_index default_policy default_interval i

	# Commas split swiftDialog dropdown values, so swap them out of the display names
	local display_names=( "${policy_names[@]//,/ -}" )

	# Find the display name for the default policy ID
	for (( i = 1; i <= ${#policy_ids}; i++ )); do
		[[ "${policy_ids[$i]}" == "$policy_id" ]] && default_policy="${display_names[$i]}"
	done

	# Find the label for the default interval
	default_interval="${interval_labels[${valid_intervals[(Ie)$flush_interval]}]}"

	dialog_output=$("$dialog_bin" \
		--bannerimage "${banner_color}" \
		--bannertitle "${script_title}" \
		--message "Choose a policy and which logs to flush" \
		--icon "$dialog_icon" \
		--selecttitle "Policy" \
		--selectvalues "${(j:,:)display_names}" \
		--selectdefault "$default_policy" \
		--selecttitle "Interval" \
		--selectvalues "${(j:,:)interval_labels}" \
		--selectdefault "$default_interval" \
		--button1text "Flush" \
		--button2text "Cancel" \
		--json \
		--width 550 \
		--height 340 \
		--buttonstyle center \
		--moveable 2>/dev/null)

	[[ $? -ne 0 ]] && return 1

	# swiftDialog indexes start at 0, zsh arrays start at 1
	policy_index=$(echo "$dialog_output" | /usr/bin/jq -r '.Policy.selectedIndex')
	interval_index=$(echo "$dialog_output" | /usr/bin/jq -r '.Interval.selectedIndex')

	policy_id="${policy_ids[$((policy_index + 1))]}"
	policy_name="${policy_names[$((policy_index + 1))]}"
	flush_interval="${valid_intervals[$((interval_index + 1))]}"
	interval_label="${interval_labels[$((interval_index + 1))]}"
}

# Shows the final result to the user
showResultDialog() {
	"$dialog_bin" \
		--bannerimage "${banner_color}" \
		--bannertitle "${script_title}" \
		--message "$1" \
		--icon "$dialog_icon" \
		--button1text "OK" \
		--width 550 \
		--height 340 \
		--buttonstyle center \
		--moveable &>/dev/null
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf API
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Gets a bearer token using the entered credentials
getJamfToken() {
	jamf_token=$(/usr/bin/curl -s -X POST "${jamf_url}/api/v1/auth/token" \
		-u "${jamf_user}:${jamf_pass}" | /usr/bin/jq -r '.token // empty')

	unset jamf_pass
	[[ -n "$jamf_token" ]]
}

# Invalidates the bearer token on any exit
invalidateJamfToken() {
	[[ -z "$jamf_token" ]] && return
	/usr/bin/curl -s -o /dev/null -X POST "${jamf_url}/api/v1/auth/invalidate-token" \
		-H "Authorization: Bearer ${jamf_token}"
	jamf_token=""
}

# Gets every enabled policy, sorted by name, and fills policy_ids and policy_names
getEnabledPolicies() {
	local all_ids line policy_list tmp_dir

	# createdBy/jss skips the auto-generated Jamf Remote policies
	all_ids=( $(/usr/bin/curl -s -X GET "${jamf_url}/JSSResource/policies/createdBy/jss" \
		-H "Authorization: Bearer ${jamf_token}" \
		-H "Accept: application/json" | /usr/bin/jq -r '.policies[].id') )

	# Download each policy's General info 20 at a time into a temp folder
	tmp_dir=$(/usr/bin/mktemp -d /var/tmp/ORGFlushPolicyLogs.XXXXX)
	printf '%s\n' $all_ids | /usr/bin/xargs -P 20 -I {} \
		/usr/bin/curl -s -o "${tmp_dir}/{}.json" \
		-X GET "${jamf_url}/JSSResource/policies/id/{}/subset/General" \
		-H "Authorization: Bearer ${jamf_token}" \
		-H "Accept: application/json"

	# Keep the enabled ones as "name<tab>id", sorted by name
	policy_list=$(/usr/bin/jq -r 'select(.policy.general.enabled == true) | "\(.policy.general.name)\t\(.policy.general.id)"' \
		"${tmp_dir}"/*.json 2>/dev/null | /usr/bin/sort -f)
	/bin/rm -rf "${tmp_dir}"

	for line in ${(f)policy_list}; do
		policy_names+=("${line%$'\t'*}")
		policy_ids+=("${line##*$'\t'}")
	done
}

# Flushes the policy logs older than the set interval and returns the HTTP code
flushPolicyLogs() {
	/usr/bin/curl -s -o /dev/null -w "%{http_code}" \
		-X DELETE "${jamf_url}/JSSResource/logflush/policy/id/${policy_id}/interval/${flush_interval}" \
		-H "Authorization: Bearer ${jamf_token}"
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
/usr/bin/touch "$logfile"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown "$logged_in_user" "$log_dir" "$logfile"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " Flush Policy Logs" "banner"
logMe "================================================================" "banner"
logMe ""

# Make sure someone is actually logged in
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	logError "No user logged in"
	exitScript 1
fi

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Preflight
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Preflight" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Strip any trailing slash from the URL
jamf_url="${jamf_url%/}"

[[ -z "$jamf_url" ]] && logError "Jamf Pro URL (\$4) not set" && exitScript 1
[[ ! -x "$dialog_bin" ]] && logError "swiftDialog not found at $dialog_bin" && exitScript 1

if (( ! ${valid_intervals[(Ie)$flush_interval]} )); then
	logError "Invalid flush interval: $flush_interval"
	exitScript 1
fi

logSuccess "Jamf Pro URL: $jamf_url"
logSuccess "Default policy ID: $policy_id"
logSuccess "Default flush interval: $flush_interval"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Authenticate
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Authenticate" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if ! showCredsDialog; then
	logWarn "Login cancelled by user"
	exitScript 0
fi

if ! getJamfToken; then
	logError "Could not authenticate with Jamf Pro"
	showResultDialog "❌ Could not authenticate with Jamf Pro.  \nCheck your username and password."
	exitScript 1
fi

trap 'closeLoadingDialog; invalidateJamfToken' EXIT INT TERM
logSuccess "Authenticated as $jamf_user"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Select Policy
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Select Policy" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

showLoadingDialog
getEnabledPolicies
closeLoadingDialog

if [[ ${#policy_ids} -eq 0 ]]; then
	logError "No enabled policies found"
	showResultDialog "❌ No enabled policies found."
	exitScript 1
fi

logSuccess "Enabled policies found: ${#policy_ids}"
(( ! ${policy_ids[(Ie)$policy_id]} )) && logWarn "Default policy ID $policy_id not found or not enabled"

if ! showSelectDialog; then
	logWarn "Cancelled by user"
	exitScript 0
fi

logSuccess "Policy: $policy_name (ID $policy_id)"
logSuccess "Interval: $interval_label"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Flush Policy Logs
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Flush Policy Logs" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

http_code=$(flushPolicyLogs)

if [[ "$http_code" == "200" || "$http_code" == "201" ]]; then
	logSuccess "Flushed ${interval_label:l} for $policy_name"
	showResultDialog "✅ Flushed **${interval_label:l}** for **$policy_name**."
else
	logError "Log flush failed for $policy_name (HTTP $http_code)"
	showResultDialog "❌ Log flush failed for **$policy_name** (HTTP $http_code)."
	exitScript 1
fi

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0