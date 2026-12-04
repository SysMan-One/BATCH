#!/bin/bash
#++
#  MODULE:		SMOKE.SH
#  IDENT:		X.02-03ECO06
#  REV:			02.03.06
#
#  FACILITY:		BATCH
#
#  ABSTRACT:		Functional test of the subsystem. It brings up a job controller on a temporary
#			root directory and verifies: placing a job in the queue, observance of the limit
#			on simultaneously executing jobs, retention of the entry of an abnormally
#			terminated job, removal of the entry of a successful one, the holding state
#			produced by the /HOLD and /AFTER qualifiers, aborting a job, survival of the
#			queue across a restart of the job controller, and the issue of condition values.
#
#  PARAMETERS:		$1 - full specification of the BATCH image
#			$2 - full specification of the BATCHD image
#
#  RETURNS:		0 - every check passed, 1 - a discrepancy was found.
#
#  AUTHOR:		StarLet Squad and Ruslan R. Laishev (AKA: BadAss SysMan)
#
#  CREATION DATE:	28-JUL-2026
#
#  MODIFICATION HISTORY:
#
#	28-JUL-2026	RRL	X-01-01	Initial revision.
#
#	28-JUL-2026	RRL	X-01-02	Fixed delays replaced by waiting for the expected state of the queue:
#				on a loaded machine a job did not always finish within the second
#				allowed, and the checks reported a spurious discrepancy. A check of the
#				issue of condition values was added.
#
#	28-JUL-2026	RRL	X-01-03	Messages and match patterns converted to English.
#
#	28-JUL-2026	RRL	X-01-04	A check of the delta forms of /AFTER that carry no day field was added:
#				a defect in the parser left "+3", "+:30" and "+::45" unrecognized while
#				the only form exercised by the test, "+1-", kept working.
#
#	28-JUL-2026	RRL	X-01-05	Adjusted to the message facility of UTILITY$ROUTINES: a condition
#				relayed by the utility now carries the value, and its text is looked for
#				in the log of the job controller.
#
#	28-JUL-2026	RRL	X-01-06	The job controller is started with the qualifiers of the CLI services
#				instead of the former single-letter options.
#
#	29-JUL-2026	RRL	X-01-07	The jobs the test starts are put down on cleanup. A job is a session of
#				its own and outlives the job controller, so those that sleep were lingering
#				after the test and loading the machine for whatever ran next.
#
#	29-JUL-2026	RRL	X-01-08	A check of the /RESTART qualifier was added.
#
#	29-JUL-2026	RRL	X-01-09	A check that a silent client does not hold up the controller was added.
#
#	29-JUL-2026	RRL	X-01-10	Checks of the log sweep and of the /CPU qualifier were added.
#
#	29-JUL-2026	RRL	X-01-11	A check that a change which starts nothing still reaches the journal was
#				added: the indication that the queue had changed was being discarded.
#
#	 1-AUG-2026	RRL	X-01-12	A check of the HELP command was added.
#
#	 1-AUG-2026	RRL	X-01-13	A check that an abbreviated verb reaches its own command was added.
#
#	 1-AUG-2026	RRL	X-01-14	A check that the submission names the time a held job starts was added.
#
#	 2-AUG-2026	RRL	X-01-15	A check of the log location and of /KEEP was added: the log had stopped
#				being created at all and no check noticed.
#
#	 2-AUG-2026	RRL	X-01-16	A check that SHOW honours an entry number was added.
#
#	 2-AUG-2026	RRL	X-01-17	A check that times are local, on both sides, was added.
#
#	 2-AUG-2026	RRL	X-01-18	A check that an unknown tag in a journal record is passed over.
#
#	 2-AUG-2026	RRL	X-01-19	A check of the ANALYZE command was added.
#
#	 2-AUG-2026	RRL	X-01-20	A check that the log holds the whole of a run was added.
#
#	 2-AUG-2026	RRL	X-01-21	A check of the /USER qualifier was added.
#
#	31-AUG-2026	RRL	X-01-22	A check that the three help libraries hold the same topics. A
#					translation falls behind silently - the command answers, in the wrong
#					language - and it had fallen behind twice before anyone noticed.
#
#	31-AUG-2026	RRL	X-01-23	And a check that the three User's Guides speak of the same commands and
#					conditions. Their prose is not compared - a translation is not a
#					transliteration - but the names a reader looks up must be in all three.
#					It found two conditions missing from the French the first time it ran.
#
#	 8-SEP-2026	RRL	X-01-24	A check of the SET ENTRY command: an attribute altered in place, the
#					negated forms, what the state of a job allows, and a command that names
#					nothing.
#
#	 8-OCT-2026	RRL	X-01-25	SHOW without /ALL displays the jobs that wait: check 3 now expects the held
#					job in the ordinary display, and check 2 is joined by one of a successful
#					job kept by /RETAIN=ALWAYS, which only /ALL displays.
#
#	18-OCT-2026	RRL	X-01-26	The check of DELETE looks for the refused element in the text of IVENTRY:
#					the text carried a printf conversion the FAO engine printed as it stood,
#					and the mnemonic alone did not show it. A static check is added that every
#					message text and the message reference of the manuals are written for the
#					FAO engine and that every diagnostic goes through $PUTMSG_FAO.
#
#	18-OCT-2026	RRL	X-02-02	Revision raised to X-02-02 together with the product; no change of its own.
#
#	25-OCT-2026	RRL	X-02-02ECO01 The check of a paused queue is made by the privileged user only: the
#					controller grants /PAUSE to him alone, and run by anybody else the check
#					failed and every check after it with it. Anybody else is now shown that
#					the pause is refused, as BATCH$_NOPRIVQUE, and the queue stays open; the
#					Russian and French User's Guides are to speak of NOPRIVQUE.
#
#	28-OCT-2026	CLD	X-02-02ECO02 A script renumbered with its disk: the device is changed by hand in the
#					journal while a controller of its own is down. With the file system
#					pinned the job runs, as SCRIPTDEV; a record without one is SCRIPTCHG.
#					The User's Guides are to speak of SCRIPTDEV.
#
#	11-NOV-2026	CLD	X-02-02ECO03 "not the privileged user, /USER is not exercised" was said
#					to root as well, after the /USER checks had passed: its test was
#					[ "1" = "0" ] rather than the user id.
#
#	29-NOV-2026	RRL	X.02-03ECO01 Checks of the file of the queue states and of a range of entries: the
#					pauses it records are restored with no journal (TheWorks 48-111); a line
#					over 95 characters is not split into a second queue, and is restored
#					paused, and a last line without its LF is read (48-110); DELETE
#					1-4294967295 acts on the entries there are and ends at once, and a range
#					that holds none is NOENTRANGE (48-109). The User's Guides are to speak of
#					NOENTRANGE and QUELINELONG.
#
#	29-NOV-2026	RRL	X.02-03ECO02 Checks of the save of queues.dat (TheWorks todo of 29-NOV-2026): a save
#					that cannot open queues.tmp, and one whose write fails half way, leave
#					queues.dat as it was and no queues.tmp behind; a queues.dat a failed read
#					cut short at start is not written over until it reads whole; a cut name
#					adds no queue; a queue made up for orphans takes its line once read, and
#					a known queue paused by a line cut in a field gets its pause back. The
#					last three take the fault module, the fourth argument, and are passed
#					over without it. The User's Guides are to speak of QUENOSAVE and
#					QUEREREAD.
#
#	 3-DEC-2026	RRL	X.02-03ECO04 A job that cannot be started says why (TheWorks 49-59): one
#					with /CPU=1000 fails sched_setaffinity() before its log is open, and
#					the log of the controller is to hold its EXECERR with errno 22. The
#					User's Guides are to speak of EXECERR and EXECSTS.
#
#	 3-DEC-2026	RRL	X.02-03ECO05 A job of a detached controller lists its descriptors: none is
#					to be the log of the controller, a socket or a pipe.
#	 3-DEC-2026	RRL	X.02-03ECO06 PURGE /CONFIRM asks only at a terminal (script(1)): a refusal there
#					keeps the entry, redirected input is taken as confirmed, and without
#					/CONFIRM nothing is asked at a terminal either (TheWorks 49-75).
#--
#

set -u

g_batch="${1:?the specification of the BATCH image is required}"
g_batchd="${2:?the specification of the BATCHD image is required}"

#
#  The root of the sources, so that the help library built beside them can be found. Optional: a
#  test run by hand needs only the two images.
#
g_srcdir="${3:-.}"

#
#  The module that makes a read or a write of queues.dat fail, preloaded into a job controller of
#  its own. Optional as well: without it the checks that need it are passed over.
#
g_fault="${4:-}"

g_root="$(mktemp -d /tmp/batch-smoke.XXXXXX)"
g_pid=""
g_fail=0

export BATCH_ROOT="${g_root}"

#
#  Stop the job controller and remove the temporary directory whatever the outcome.
#
l_cleanup ()
{
	local l_p l_i

	if [ -n "${g_pid}" ] ; then
		kill "${g_pid}" 2>/dev/null
		wait "${g_pid}" 2>/dev/null
	fi

	#
	#  A job is a session of its own and outlives the job controller, so the ones this test started
	#  have to be put down explicitly; check 7 orphans some of them on purpose, and those the queue
	#  no longer knows at all. The signal goes to the process group rather than to the interpreter
	#  alone, since what sleeps is its child. A job is the leader of its own group, so its
	#  identifier serves as the identifier of the group - the same property the DELETE command
	#  relies upon. The children of the interpreter are taken first and the interpreter after them,
	#  by identifier: a negative number naming a group is read by KILL as an option of its own.
	#
	#  The sweep is made twice: a job the controller had just created may not yet appear in the
	#  process list at the moment of the first one.
	#
	for l_i in 1 2 ; do
		for l_p in $(pgrep -f "${g_root}/scripts/" 2>/dev/null) ; do
			pkill -P "${l_p}" 2>/dev/null
			kill "${l_p}" 2>/dev/null
		done

		sleep 0.2
	done

	rm -rf "${g_root}"
}

trap l_cleanup EXIT

#
#  Record the result of one check.
#
l_check ()
{
	if [ "$1" = "0" ] ; then
		echo "%BATCH-S-SMOKE, $2"
	else
		echo "%BATCH-E-SMOKE, $2"
		g_fail=1
	fi
}

#
#  Wait for the socket file to appear, for at most five seconds.
#
l_wait_sock ()
{
	local l_i

	for l_i in $(seq 1 50) ; do
		[ -S "${g_root}/batch.sock" ] && return 0
		sleep 0.1
	done

	return 1
}

#
#  Wait for a pattern to appear in the output of a command. This replaces a fixed delay: the time a
#  job takes to run depends on the load of the machine and is not known in advance.
#
#  $1 - the pattern sought, followed by the arguments of the BATCH command.
#
l_wait_for ()
{
	local l_i l_pat

	l_pat="$1"
	shift

	for l_i in $(seq 1 100) ; do
		"${g_batch}" "$@" 2>/dev/null | grep -q "${l_pat}" && return 0
		sleep 0.1
	done

	return 1
}

#
#  Wait for a pattern to disappear from the output of a command.
#
#  $1 - the pattern, followed by the arguments of the BATCH command.
#
l_wait_gone ()
{
	local l_i l_pat

	l_pat="$1"
	shift

	for l_i in $(seq 1 100) ; do
		"${g_batch}" "$@" 2>/dev/null | grep -q "${l_pat}" || return 0
		sleep 0.1
	done

	return 1
}

#
#  Start the job controller in the foreground, retaining its process identifier.
#
l_start ()
{
	"${g_batchd}" /FOREGROUND /VERBOSE "/ROOT=${g_root}" /JOB_LIMIT=2 >>"${g_root}/batchd.log" 2>&1 &
	g_pid=$!
	l_wait_sock
}

echo "%BATCH-I-SMOKE, test root directory ${g_root}"

mkdir -p "${g_root}/scripts"

cat > "${g_root}/scripts/ok.sh" <<'EOF'
echo "P1=${P1} entry=${BATCH_ENTRY}"
exit 0
EOF

cat > "${g_root}/scripts/fail.sh" <<'EOF'
echo "about to fail"
exit 7
EOF

cat > "${g_root}/scripts/long.sh" <<'EOF'
sleep 30
EOF

if ! l_start ; then
	echo "%BATCH-F-SMOKE, the job controller did not come up"
	exit 1
fi

l_check 0 "job controller started, pid=${g_pid}"

#
#  Check 1. A job with a nonzero exit status is retained in the queue and is visible without /ALL.
#
"${g_batch}" submit "${g_root}/scripts/fail.sh" /NAME=badjob >/dev/null 2>&1
l_wait_for "exit=7" show
l_check $? "abnormally terminated job retained with exit=7"

#
#  Check 2. A successful job is removed from the queue and is not visible even with /ALL.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=goodjob '/PARAMETERS=(alpha)' >/dev/null 2>&1
l_wait_gone "goodjob" show /all
l_check $? "successful job removed from the queue"

#
#  Check 2a. A successful job kept by /RETAIN=ALWAYS is displayed only with /ALL: there is nothing in
#  its entry to be acted upon, and an ordinary SHOW is the queue as it stands to be worked.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=keptjob /RETAIN=ALWAYS '/PARAMETERS=(alpha)' >/dev/null 2>&1
l_wait_for "keptjob .*exit=0" show /all
"${g_batch}" show      > "${g_root}/show2a.txt" 2>&1
"${g_batch}" show /all > "${g_root}/show2b.txt" 2>&1

grep -q "keptjob" "${g_root}/show2b.txt" && ! grep -q "keptjob" "${g_root}/show2a.txt"
l_check $? "successful job kept by /RETAIN=ALWAYS shown only with /ALL"

#
#  Check 3. The /HOLD qualifier leaves a job in the holding state, displayed with and without /ALL.
#
l_ent=$("${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=heldjob /HOLD 2>/dev/null \
		| sed -n 's/.*entry \([0-9]*\).*/\1/p')

"${g_batch}" show /all > "${g_root}/show3.txt" 2>&1
"${g_batch}" show      > "${g_root}/show4.txt" 2>&1

grep -q "heldjob" "${g_root}/show3.txt" && grep -q "Holding" "${g_root}/show3.txt" \
	&& grep "heldjob" "${g_root}/show4.txt" | grep -q "Holding"
l_check $? "job submitted with /HOLD is holding and shown without /ALL"

#
#  Check 4. An /AFTER time in the future likewise yields the holding state.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=laterjob '/AFTER=+1-' >/dev/null 2>&1
l_wait_for "laterjob" show /all
"${g_batch}" show /all > "${g_root}/show5.txt" 2>&1

grep "laterjob" "${g_root}/show5.txt" | grep -q "Holding"
l_check $? "job submitted with a future /AFTER is holding"

#
#  Check 5. Observance of the job limit: with /JOB_LIMIT=2, two of three jobs execute and one waits.
#
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=lj1 >/dev/null 2>&1
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=lj2 >/dev/null 2>&1
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=lj3 >/dev/null 2>&1
l_wait_for "lj2 *Executing" show /all
"${g_batch}" show /all > "${g_root}/show6.txt" 2>&1

l_exec=$(grep -c "Executing" "${g_root}/show6.txt")
l_pend=$(grep -c "Pending" "${g_root}/show6.txt")

[ "${l_exec}" = "2" ] && [ "${l_pend}" = "1" ]
l_check $? "job limit observed: Executing=${l_exec}, Pending=${l_pend}"

#
#  Check 6. Removal of a held entry by the DELETE command.
#
"${g_batch}" delete "${l_ent}" >/dev/null 2>&1
"${g_batch}" show /all > "${g_root}/show7.txt" 2>&1

! grep -q "heldjob" "${g_root}/show7.txt"
l_check $? "entry ${l_ent} removed by DELETE"

#
#  Check 7. Survival across a restart of the job controller: the entry of the abnormally terminated
#  job is to remain, and the jobs that were executing are to become retained as orphans.
#
kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""

l_start
l_wait_for "badjob" show /all
"${g_batch}" show /all > "${g_root}/show8.txt" 2>&1

grep -q "badjob" "${g_root}/show8.txt" && grep -q "laterjob" "${g_root}/show8.txt"
l_check $? "queue restored from the journal after a restart"

#
#  Check 8. Command line parsing: an absolute path is not to be taken for a qualifier, and an
#  unrecognized qualifier is to be rejected.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=pathjob >/dev/null 2>&1
l_sts1=$?
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NOSUCHQUAL=1 >/dev/null 2>&1
l_sts2=$?

[ "${l_sts1}" = "0" ] && [ "${l_sts2}" != "0" ]
l_check $? "absolute path taken as a parameter, unrecognized qualifier rejected"

#
#  Check 9. Delta forms of /AFTER that carry no day field. They differ from the form used above in
#  that the day field and its separating dash are absent altogether.
#
l_naft=0

for l_spec in "+3" "+:30" "+::45" ; do
	"${g_batch}" submit "${g_root}/scripts/ok.sh" "/NAME=aft${l_naft}" "/AFTER=${l_spec}" >/dev/null 2>&1 || break
	l_wait_for "aft${l_naft} *Holding" show /all || break
	l_naft=$((l_naft + 1))
done

[ "${l_naft}" = "3" ]
l_check $? "delta forms +3, +:30 and +::45 accepted and left holding"

#
#  Check 10. Diagnostics are issued as condition values of the facility: the mnemonic comes from the
#  message table of the library. A condition produced by the job controller is reported by the utility
#  as a value, while its readable text appears in full in the log of the job controller.
#
"${g_batch}" delete 99999 > "${g_root}/cond1.txt" 2>&1
"${g_batch}" submit /no/such/script.sh > "${g_root}/cond2.txt" 2>&1

grep -q "%BATCH-E-SUBREJECT" "${g_root}/cond1.txt" \
	&& grep -q "%BATCH-E-NOSUCHENT" "${g_root}/batchd.log" \
	&& grep -q "%BATCH-E-NOSCRIPT" "${g_root}/cond2.txt"
l_check $? "conditions of the utility and of the controller issued with their mnemonics"

#
#  Check 11. The /RESTART qualifier. A job so submitted goes back into the queue when the controller
#  is started again, whereas one without it is kept as orphaned.
#
#  The queue still holds the jobs of check 5, and with a limit of two the new ones would only be
#  pending. It is emptied first so that both of them actually run.
#
for l_e in $("${g_batch}" show /all 2>/dev/null | awk '/^ *[0-9]+ / { print $1 }') ; do
	"${g_batch}" delete "${l_e}" >/dev/null 2>&1
done

l_wait_gone "lj[123]" show /all

"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=durable /RESTART >/dev/null 2>&1
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=fragile >/dev/null 2>&1
l_wait_for "durable *Executing" show /all
l_wait_for "fragile *Executing" show /all

kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""

l_start
l_wait_for "durable" show /all
"${g_batch}" show /all > "${g_root}/show9.txt" 2>&1

grep "durable" "${g_root}/show9.txt" | grep -qE "Pending|Executing" \
	&& grep "fragile" "${g_root}/show9.txt" | grep -q "Retained" \
	&& grep -q "%BATCH-S-JOBREQUEUED" "${g_root}/batchd.log"
l_check $? "job submitted with /RESTART requeued, one without it kept as orphaned"

#
#  Check 12. A client that connects and then says nothing must hold up nobody but itself. The
#  connection is opened by a helper, since the shell cannot open a socket of the UNIX domain; where
#  no interpreter for it is to be found the check is passed over rather than failed.
#
if command -v python3 >/dev/null 2>&1 ; then
	cat > "${g_root}/mute.py" <<EOF
import socket, time
s = socket.socket(socket.AF_UNIX)
s.connect("${g_root}/batch.sock")
time.sleep(5)
s.close()
EOF
	python3 "${g_root}/mute.py" &
	l_mute=$!
	sleep 0.5

	l_t0=$(date +%s)
	"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=served >/dev/null 2>&1
	l_sts=$?
	l_t1=$(date +%s)

	kill "${l_mute}" 2>/dev/null
	wait "${l_mute}" 2>/dev/null

	[ "${l_sts}" = "0" ] && [ $((l_t1 - l_t0)) -lt 3 ]
	l_check $? "a silent client does not hold up the controller"
else
	echo "%BATCH-I-SMOKE, no python3 to open a socket with, the silent client is not exercised"
fi

#
#  Check 13. The log directory is swept of what belongs to no entry, and the /CPU qualifier is
#  verified when the command is entered.
#
touch -d "10 days ago" "${g_root}/log/stale_999.log" 2>/dev/null || touch "${g_root}/log/stale_999.log"

kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""
l_start

l_i=0

while [ "${l_i}" -lt 30 ] ; do
	[ -f "${g_root}/log/stale_999.log" ] || break
	sleep 0.1
	l_i=$((l_i + 1))
done

[ ! -f "${g_root}/log/stale_999.log" ]
l_check $? "a job log left behind is swept from the log directory"

"${g_batch}" submit "${g_root}/scripts/ok.sh" /CPU=0 >/dev/null 2>&1
l_sts1=$?
"${g_batch}" submit "${g_root}/scripts/ok.sh" /CPU=0-x >/dev/null 2>&1
l_sts2=$?

[ "${l_sts1}" = "0" ] && [ "${l_sts2}" != "0" ]
l_check $? "a well formed processor list is accepted and a malformed one rejected"

#
#  A job that cannot be started says why before it exits with 126 (X.02-03ECO04): a processor that is
#  not there fails sched_setaffinity() before the job log is open, so the line is in the log of the
#  controller, which the created process inherits.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=nocpujob /CPU=1000 >/dev/null 2>&1
l_ent=$("${g_batch}" show 2>/dev/null | awk '/nocpujob/ { print $1; exit }')
l_wait_for "exit=126" show

grep -q "%BATCH-E-EXECERR, job ${l_ent:-X} cannot be started: sched_setaffinity() failed, errno: 22" "${g_root}/batchd.log"
l_check $? "a job that cannot be started says which step failed (EXECERR)"

#
#  Check 14. A change that the scheduler does not follow with one of its own must reach the journal
#  all the same. A job placed with /HOLD starts nothing, so nothing else marks the queue as changed.
#
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=solitary /HOLD >/dev/null 2>&1
l_wait_for "solitary" show /all

kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""
l_start
l_wait_for "solitary" show /all

"${g_batch}" show /all 2>/dev/null | grep -q "solitary"
l_check $? "a queued job that starts nothing survives a restart of the controller"

#
#  Check 15. The HELP command answers out of the help library of the subsystem. The library is
#  looked for beside the images and in the current directory as well, so a build tree that has not
#  been installed can be exercised; where the library was not built at all - a system without
#  HELPTRAN - the check is passed over rather than failed.
#
if [ -f "${g_srcdir}/doc/batch.hlb" ] ; then
	l_here=`pwd`
	cd "${g_srcdir}/doc" || exit 1

	case "${g_batch}" in
	/*)	l_img="${g_batch}" ;;
	*)	l_img="${l_here}/${g_batch}" ;;
	esac

	A=`"${l_img}" help submit 2>&1`
	B=`"${l_img}" help submit /after 2>&1`
	C=`"${l_img}" help nosuchtopic 2>&1`

	cd "${l_here}" || exit 1

	echo "${A}" | grep -q "Queues a shell script" \
		&& echo "${B}" | grep -q "before which the job is not to start" \
		&& echo "${C}" | grep -q "%BATCH-E-NOSUCHTOPIC"
	l_check $? "the HELP command answers a topic, a subtopic and refuses an unknown one"
else
	echo "%BATCH-I-SMOKE, no help library was built, the HELP command is not exercised"
fi

#
#  Check 16. An abbreviated verb reaches the command it abbreviates. The CLI services accept an
#  unambiguous leading portion, and a dispatch that resolved the verb a second time of its own
#  disagreed with them: every abbreviation fell through to the last branch, so DEL released the
#  entry it was meant to delete.
#
"${g_batch}" subm "${g_root}/scripts/long.sh" /NAME=abbrev /HOLD >/dev/null 2>&1
l_sts1=$?
l_wait_for "abbrev *Holding" show /all

l_e=`"${g_batch}" show /all 2>/dev/null | awk '/abbrev/ { print $1 }'`

"${g_batch}" del "${l_e}" >/dev/null 2>&1
l_sts2=$?
l_wait_gone "abbrev" show /all

"${g_batch}" show /all 2>/dev/null | grep -q "abbrev"
l_sts3=$?

[ "${l_sts1}" = "0" ] && [ "${l_sts2}" = "0" ] && [ "${l_sts3}" != "0" ]
l_check $? "an abbreviated verb reaches the command it abbreviates"

#
#  Check 17. The submission names the time a held job is to start. A delta specification is easy to
#  write and hard to read back - "+7" is seven hours and "+7-" is seven days - so a job held for the
#  wrong span is indistinguishable from one held for the right span until the span has passed.
#
A=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=until7h '/AFTER=+7' 2>&1`
B=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=until7d '/AFTER=+7-' 2>&1`
C=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=heldonly /HOLD 2>&1`

echo "${A}" | grep -q "holding until" && echo "${B}" | grep -q "holding until" \
	&& [ "`echo \"${A}\" | sed 's/.*holding until //'`" != "`echo \"${B}\" | sed 's/.*holding until //'`" ] \
	&& echo "${C}" | grep -q "QUEUEDHELD"
l_check $? "the submission names the time a held job is to start"

#
#  The same time appears in the summary listing, so that finding out when a job starts does not
#  call for /FULL. A job held without a time, and one that has run, keep what the column held
#  before: what became of them.
#
D=`"${g_batch}" show /all 2>/dev/null`

echo "${D}" | awk '/until7d/ { print $NF }' | grep -q ':' \
	&& echo "${D}" | awk '/heldonly/ { print $NF }' | grep -q '^-$'
l_check $? "the summary listing names the time a held job is to start"

#
#  Check 18. The log of a job goes into the directory it was submitted from, as it does in OpenVMS,
#  and /KEEP preserves it there. The log is opened by the controller before it assumes the identity
#  of the submitter, so its absence is not a permission of the submitter's but a defect: a job that
#  ran and wrote nothing anywhere means the descriptor never named the file.
#
l_here=`pwd`
mkdir -p "${g_root}/subdir"
cd "${g_root}/subdir" || exit 1

case "${g_batch}" in
/*)	l_img="${g_batch}" ;;
*)	l_img="${l_here}/${g_batch}" ;;
esac

BATCH_ROOT="${g_root}" "${l_img}" submit "${g_root}/scripts/ok.sh" /NAME=logkeep /KEEP >/dev/null 2>&1
BATCH_ROOT="${g_root}" "${l_img}" submit "${g_root}/scripts/ok.sh" /NAME=lognokeep    >/dev/null 2>&1

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -f "${g_root}/subdir/logkeep_"*.log ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

sleep 1

ls "${g_root}/subdir/logkeep_"*.log >/dev/null 2>&1
l_sts1=$?
ls "${g_root}/subdir/lognokeep_"*.log >/dev/null 2>&1
l_sts2=$?

cd "${l_here}" || exit 1

[ "${l_sts1}" = "0" ] && [ "${l_sts2}" != "0" ]
l_check $? "the log is written where the job was submitted from, and /KEEP preserves it"

#
#  Check 19. SHOW displays the entry it is given and nothing else. An entry named this way is shown
#  whatever state it holds, so that SHOW of an entry does not depend upon /ALL as SHOW of the queue
#  does; an entry that does not exist is a condition rather than an empty display, the enquirer
#  having asked about one entry and being owed an answer about that entry.
#
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=seen /HOLD >/dev/null 2>&1
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=unseen /HOLD >/dev/null 2>&1
l_wait_for "unseen" show /all

l_e=`"${g_batch}" show /all 2>/dev/null | awk '/ seen /  { print $1 }'`

O=`"${g_batch}" show "${l_e}" 2>&1`
"${g_batch}" show 99999 >/dev/null 2>&1
l_sts=$?

echo "${O}" | grep -q "seen" && ! echo "${O}" | grep -q "unseen" && [ "${l_sts}" != "0" ]
l_check $? "SHOW displays the entry it is given, and refuses one that does not exist"

#
#  Check 20. Times are shown by the reader's clock, and an absolute /AFTER is read by it too. The
#  two go together: were only one of them local, a time entered and then displayed would come back
#  altered, which is worse than either convention taken on its own.
#
l_h=`TZ=UTC date -u '+%Y'`
l_when="31-DEC-${l_h}:23:30"

TZ=Etc/GMT-5 "${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=tzjob "/AFTER=${l_when}" > "${g_root}/tz.txt" 2>&1
l_wait_for "tzjob" show /all

l_shown=`TZ=Etc/GMT-5 "${g_batch}" show /all /full 2>/dev/null | awk '/Not before/ { print $4, $5 }'`
l_utc=`TZ=UTC "${g_batch}" show /all /full 2>/dev/null | awk '/Not before/ { print $4, $5 }'`

#  Read and shown in one zone, the reading comes back unaltered; read in one and shown in another,
#  it differs by the five hours between them.
echo "${l_shown}" | grep -q "23:30:00" && [ "${l_shown}" != "${l_utc}" ]
l_check $? "a time is shown by the clock of whoever reads it, and read by his clock too"

#
#  Check 21. A record of the journal describes itself, so a tag the reader does not know is passed
#  over rather than ending the load. That is what lets a journal cross a revision of the software in
#  either direction, and it is tested by forging a record with a tag no revision assigns: a reader
#  that stumbles over it would lose the whole queue.
#
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=survivor /HOLD /PRIORITY=177 >/dev/null 2>&1
l_wait_for "survivor" show /all

kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""

#  A tag of 4000 belongs to no revision; it is appended to the first record of the journal
python3 - "${g_root}/journal.dat" <<'EOF_PY' 2>/dev/null
import struct, sys

p = sys.argv[1]
d = bytearray(open(p, 'rb').read())

hdr = 16                                        #  magic, version, count, entry
rl  = struct.unpack_from('<I', d, hdr)[0]       #  length of the first record
rec = bytearray(d[hdr + 4 : hdr + 4 + rl])

tlv = struct.pack('>HH', (0 << 12) | 4000, 4) + b'\xde\xad\xbe\xef'
ulen = struct.unpack_from('>I', rec, 8)[0]      #  payload length in the record header
struct.pack_into('>I', rec, 8, ulen + len(tlv))
rec += tlv

d[hdr : hdr + 4 + rl] = struct.pack('<I', len(rec)) + rec
open(p, 'wb').write(bytes(d))
EOF_PY

#
#  A copy is taken before the controller is started again: loading the journal and writing it back
#  is what drops the forged tag, which is precisely the behaviour under test.
#
cp "${g_root}/journal.dat" "${g_root}/tags.dat"

l_start
l_wait_for "survivor" show /all

"${g_batch}" show /all /full 2>/dev/null | grep -A4 "job survivor" | grep -q "177"
l_check $? "a record carrying an unknown tag is still read, the tag being passed over"

#
#  ANALYZE names such a tag and shows its value, so a journal written by a later revision can be
#  told apart from one quietly corrupted. It is not counted a fault: passing over what one does not
#  know is the whole point of the format.
#
"${g_batch}" analyze "${g_root}/tags.dat" > "${g_root}/tags.txt" 2>&1
l_sts=$?

grep -q "tag 4000" "${g_root}/tags.txt" && grep -q "DE AD BE EF" "${g_root}/tags.txt" \
	&& grep -q "no fault found" "${g_root}/tags.txt" && [ "${l_sts}" = "0" ]
l_check $? "ANALYZE names an unknown tag and shows its octets, counting it no fault"

#
#  Check 22. ANALYZE reads the journal directly, so it serves where the controller will not start -
#  which is when it is wanted most - and it says so when the file is damaged rather than pronouncing
#  it sound.
#
"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=analysed /HOLD >/dev/null 2>&1
l_wait_for "analysed" show /all

kill "${g_pid}" 2>/dev/null
wait "${g_pid}" 2>/dev/null
g_pid=""

BATCH_ROOT="${g_root}" "${g_batch}" analyze /dump > "${g_root}/an.txt" 2>&1
l_sts1=$?

cp "${g_root}/journal.dat" "${g_root}/bad.dat"
printf '\377\377\000\000' | dd of="${g_root}/bad.dat" bs=1 seek=20 conv=notrunc >/dev/null 2>&1

"${g_batch}" analyze "${g_root}/bad.dat" > "${g_root}/bad.txt" 2>&1
l_sts2=$?

l_start

[ "${l_sts1}" = "0" ] && grep -q "no fault found" "${g_root}/an.txt" \
	&& grep -q "analysed" "${g_root}/an.txt" \
	&& [ "${l_sts2}" != "0" ] && grep -q "fault" "${g_root}/bad.txt"
l_check $? "ANALYZE reports a sound journal as sound and a damaged one as damaged"

#
#  Check 25. The log of the controller holds the whole of a run, the identification and the loading
#  of the journal included, and not merely the part that follows the detaching; the terminal, which
#  is let go at that point, is told the outcome and where to read the rest.
#
rm -rf "${g_root}/lgrun"
mkdir -p "${g_root}/lgrun"

"${g_batchd}" "/ROOT=${g_root}/lgrun" > "${g_root}/lg.out" 2> "${g_root}/lg.err"
l_sts1=$?
sleep 1

l_pid2=`pgrep -f "ROOT=${g_root}/lgrun" | head -1`

#  A second controller on the same root cannot start, and must say so on the terminal
"${g_batchd}" "/ROOT=${g_root}/lgrun" > /dev/null 2> "${g_root}/lg2.err"
l_sts2=$?

#
#  "pkill batchd && batchd" is an ordinary way to restart the thing, and a controller that has been
#  signalled holds its socket until it has finished stopping: the successor must wait for that
#  rather than refuse at once.
#
kill "${l_pid2}" 2>/dev/null && "${g_batchd}" "/ROOT=${g_root}/lgrun" > /dev/null 2>&1
l_sts3=$?
sleep 1

l_pid3=`pgrep -f "ROOT=${g_root}/lgrun" | head -1`
[ -n "${l_pid3}" ] && kill "${l_pid3}" 2>/dev/null

[ "${l_sts3}" = "0" ] \
	&& [ "${l_sts1}" = "0" ] && grep -q "CTLSTARTED" "${g_root}/lgrun/batchd.log" \
	&& grep -q "IDENT" "${g_root}/lgrun/batchd.log" \
	&& grep -q "CTLSTARTED" "${g_root}/lg.err" \
	&& [ "${l_sts2}" != "0" ] && grep -q "CTLNOSTART" "${g_root}/lg2.err"
l_check $? "the log holds a whole run, the terminal is told, and a restart is not refused"

#
#  Check 25a. A job inherits no descriptor of the controller (X.02-03ECO05): a detached controller keeps its
#  log, the self-pipe, the listening socket and the connection of the submission open, and a job -
#  one of another user as well - is not to write that log or accept on that socket. The job looks
#  at its own descriptors (by ls, not a command substitution, whose pipe would be one); only the
#  standard streams and the script its shell reads may be there.
#
rm -rf "${g_root}/fdrun"
mkdir -p "${g_root}/fdrun"

cat > "${g_root}/scripts/fds.sh" <<'EOF'
ls -l /proc/$$/fd > "$1.tmp" && mv "$1.tmp" "$1"
EOF

"${g_batchd}" "/ROOT=${g_root}/fdrun" > /dev/null 2>&1
sleep 1
l_pid4=`pgrep -f "ROOT=${g_root}/fdrun" | head -1`

BATCH_ROOT="${g_root}/fdrun" "${g_batch}" submit "${g_root}/scripts/fds.sh" /NAME=fdjob \
	"/PARAMETERS=(${g_root}/fdrun/fds.txt)" >/dev/null 2>&1
l_i=0
while [ "${l_i}" -lt 100 ] ; do
	[ -s "${g_root}/fdrun/fds.txt" ] && break
	sleep 0.1
	l_i=$((l_i + 1))
done
[ -n "${l_pid4}" ] && kill "${l_pid4}" 2>/dev/null

[ -s "${g_root}/fdrun/fds.txt" ] && ! grep -qE "batchd\.log|socket:|pipe:" "${g_root}/fdrun/fds.txt"
l_check $? "a job inherits no descriptor of the controller (log, self-pipe, socket)"

#
#  Check 26. /USER runs a job as somebody else, and only the privileged user may ask for it: the
#  utility runs as whoever invoked it and could claim anything, so the identity is settled by the
#  controller from what the kernel reports about the sender.
#
if [ "`id -u`" = "0" ] ; then
	#  The root of the test is private to its owner, so the job itself will not get far; what is
	#  under test is whom it was to run as, and the log the controller made over to that user says
	#  so whether the job ran or not.
	"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=asuser /USER=nobody /KEEP >/dev/null 2>&1

	l_n=0
	while [ "${l_n}" -lt 25 ] ; do
		[ -f "${g_root}/log/asuser_"*.log ] 2>/dev/null && break
		l_n=`expr ${l_n} + 1`
		sleep 0.4
	done

	l_own=`stat -c '%U' "${g_root}/log/asuser_"*.log 2>/dev/null | head -1`

	"${g_batch}" submit "${g_root}/scripts/ok.sh" /USER=nosuchperson >"${g_root}/nou.txt" 2>&1
	l_sts1=$?

	#  The root of the test is private to its owner, so passage through it is granted for the sake
	#  of this one request: what is under test is the refusal, not the reaching of the socket.
	chmod 711 "${g_root}"
	chmod 755 "${g_root}/scripts"
	chmod 644 "${g_root}/scripts/ok.sh"

	su -s /bin/sh nobody -c "BATCH_ROOT=${g_root} ${g_batch} submit ${g_root}/scripts/ok.sh /USER=root" \
		>"${g_root}/nopriv.txt" 2>&1
	l_sts2=$?

	chmod 700 "${g_root}"

	[ "${l_own}" = "nobody" ] && [ "${l_sts1}" != "0" ] && grep -q "NOSUCHUSER" "${g_root}/nou.txt" \
		&& [ "${l_sts2}" != "0" ] && grep -q "NOPRIVUSER" "${g_root}/nopriv.txt"
	l_check $? "/USER runs a job as another user, and only the privileged user may ask for it"

	#
	#  Granting one user the authority of another is the one operation of this subsystem that
	#  hands out an authority rather than uses one, so the log is to hold a record of every such
	#  grant and of every refusal - naming who asked, and for whom.
	#
	grep -q "RUNASUSER.*uid 0 to run as nobody" "${g_root}/batchd.log" \
		&& grep -q "NOPRIVUSER.*to run as root" "${g_root}/batchd.log"
	l_check $? "the log records who asked to run a job as another user, and for whom"

	#
	#  A job submitted to run as somebody else belongs to that somebody at once, so its submitter
	#  would not see the entry he had just been given the number of - were the privileged user
	#  filtered by ownership as everybody else is. He may delete and release any entry, and an
	#  entry he may dispose of but cannot see is worse than useless.
	#
	"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=theirs /USER=nobody /HOLD >/dev/null 2>&1
	l_wait_for "theirs" show /all

	l_e=`"${g_batch}" show /all 2>/dev/null | awk '/theirs/ { print $1 }'`

	"${g_batch}" show "${l_e}" 2>/dev/null | grep -q "theirs"
	l_check $? "the privileged user sees an entry that belongs to another"
fi

#
#  /PAGE is a courtesy to a reader at a terminal and a nuisance to a program reading a pipe, so it
#  is granted only where there is a terminal to hold at: redirected, it must leave the output
#  exactly as it was, prompts and all absent.
#
P=`"${g_batch}" show /all /page 2>&1`
Q=`"${g_batch}" show /all 2>&1`

[ "${P}" = "${Q}" ]
l_check $? "/PAGE is accepted and leaves redirected output untouched"

if [ "`id -u`" = "0" ] ; then
	:
else
	echo "%BATCH-I-SMOKE, not the privileged user, /USER is not exercised"
fi

#
#  SYNC waits for a job and carries the answer in its exit status, so a script that has work to do
#  after a job need not read a display to learn how it went.
#
#  The number is taken from the confirmation: a job this short is gone from the queue before a
#  display could be asked for, which is precisely what SYNC is to report as success.
l_e1=`"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=syncok 2>&1 | sed -n 's/.*as entry //p'`

"${g_batch}" sync "${l_e1}" >/dev/null 2>&1
l_sts1=$?

l_e2=`"${g_batch}" submit "${g_root}/scripts/fail.sh" /NAME=syncbad 2>&1 | sed -n 's/.*as entry //p'`

"${g_batch}" sync "${l_e2}" > "${g_root}/sy.txt" 2>&1
l_sts2=$?

l_e3=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=synclong 2>&1 | sed -n 's/.*as entry //p'`

"${g_batch}" sync "${l_e3}" /TIMEOUT=2 > "${g_root}/sy2.txt" 2>&1
l_sts3=$?

[ "${l_sts1}" = "0" ] && [ "${l_sts2}" != "0" ] && grep -q "SYNCFAIL" "${g_root}/sy.txt" \
	&& [ "${l_sts3}" != "0" ] && grep -q "SYNCTMO" "${g_root}/sy2.txt"
l_check $? "SYNC waits for a job and carries its outcome in the exit status"

#
#  A log named by the client is his own affair and never the controller's: opened under the identity
#  of the job rather than under the privilege of the daemon, and never unlinked. Otherwise any user
#  who can reach the socket could have the privileged user create, truncate or take away whatever
#  file he cared to name.
#
if [ "`id -u`" = "0" ] ; then
	chmod 711 "${g_root}"
	chmod 755 "${g_root}/scripts"
	chmod 644 "${g_root}/scripts/ok.sh"

	echo "untouched" > "${g_root}/victim"
	chmod 600 "${g_root}/victim"

	su -s /bin/sh nobody -c \
	  "BATCH_ROOT=${g_root} ${g_batch} submit ${g_root}/scripts/ok.sh /NAME=evil /LOG_FILE=${g_root}/victim" \
		>/dev/null 2>&1

	sleep 2
	chmod 700 "${g_root}"

	grep -q "untouched" "${g_root}/victim" 2>/dev/null
	l_check $? "a log named by a client is neither created, truncated nor removed by the daemon"
else
	echo "%BATCH-I-SMOKE, not the privileged user, the log ownership check is not exercised"
fi


#
#  A path says nothing about the file it names for longer than it takes to say it. A script replaced
#  between the submission and the running is not the script that was submitted, and the job is not
#  to run it.
#
#  A controller of its own is used: by this point the slots of the main one are taken by the long
#  jobs the earlier checks left running, and what is under test is not the scheduler.
#
mkdir -p "${g_root}/swaprun"
cp "${g_root}/scripts/ok.sh" "${g_root}/scripts/swap.sh"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/swaprun" >"${g_root}/swaprun/log.txt" 2>&1 &
l_spid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/swaprun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

l_e=`BATCH_ROOT="${g_root}/swaprun" "${g_batch}" submit "${g_root}/scripts/swap.sh" /NAME=swapped /HOLD 2>&1 \
	| sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`

printf 'exit 0\n' > "${g_root}/scripts/swap.sh"

BATCH_ROOT="${g_root}/swaprun" "${g_batch}" release "${l_e}" >/dev/null 2>&1

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	BATCH_ROOT="${g_root}/swaprun" "${g_batch}" show /all 2>/dev/null | grep -q "exit=-1" && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

BATCH_ROOT="${g_root}/swaprun" "${g_batch}" show /all 2>/dev/null | grep "swapped" | grep -q "exit=-1" \
	&& grep -q "SCRIPTCHG" "${g_root}/swaprun/log.txt"
l_sts=$?


kill "${l_spid}" 2>/dev/null
wait "${l_spid}" 2>/dev/null

[ "${l_sts}" = "0" ]
l_check $? "a script replaced after submission is refused when the job comes to be run"

#
#  The device number of a disk is handed out at boot and need not come out the same: a board with
#  two cards found them the other way round, and a weekly job was refused as SCRIPTCHG with its
#  script untouched. The file system is pinned beside the device, and where it is the same the
#  device alone may differ - the job runs, and the controller says SCRIPTDEV. A record that has no
#  file system (one written before JRN$K_FSID) still needs its device.
#
#  The renumbering is made by hand in the journal while the controller is down: tag 52 is the device
#  (JRN$K_DEV), tag 56 the file system (JRN$K_FSID), both quadwords.
#
mkdir -p "${g_root}/devrun"
printf '#!/bin/sh\ntouch "%s/devrun/ran.$1"\n' "${g_root}" > "${g_root}/scripts/devnum.sh"
chmod 755 "${g_root}/scripts/devnum.sh"

l_devrun_start () {
	"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/devrun" >>"${g_root}/devrun/log.txt" 2>&1 &
	l_spid=$!

	l_n=0
	while [ "${l_n}" -lt 25 ] ; do
		[ -S "${g_root}/devrun/batch.sock" ] && break
		l_n=`expr ${l_n} + 1`
		sleep 0.4
	done
}

if [ "`stat -f -c %i "${g_root}/scripts"`" = "0" ] ; then
	echo "%BATCH-I-SMOKE, ${g_root} has no file system identifier, the device renumbering is not checked"
else
	l_devrun_start

	l_e1=`BATCH_ROOT="${g_root}/devrun" "${g_batch}" submit "${g_root}/scripts/devnum.sh" /NAME=renumbered \
		'/PARAMETERS=(same)' /HOLD 2>&1 | sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`
	l_e2=`BATCH_ROOT="${g_root}/devrun" "${g_batch}" submit "${g_root}/scripts/devnum.sh" /NAME=oldrecord \
		'/PARAMETERS=(old)' /HOLD 2>&1 | sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`

	kill "${l_spid}" 2>/dev/null
	wait "${l_spid}" 2>/dev/null

	python3 - "${g_root}/devrun/journal.dat" <<'EOF_PY' 2>/dev/null
import sys

p = sys.argv[1]
d = bytearray(open(p, 'rb').read())

def quad (rec, tag):
	k = bytes([0x50, tag, 0x00, 0x08])
	i = d.find(k, rec)
	return i + 4

#  Both records get another device; the second loses its file system as well
for l_n, l_rec in enumerate((d.find(b'renumbered'), d.find(b'oldrecord'))):
	l_s = d.rfind(bytes([0x50, 0x30, 0x00, 0x08]), 0, l_rec)	#  JRN$K_QTIME opens the quadwords of the record
	l_i = quad(l_s, 0x34)
	d[l_i + 7] ^= 0x01
	if l_n == 1:
		l_i = quad(l_s, 0x38)
		d[l_i : l_i + 8] = bytes(8)

open(p, 'wb').write(bytes(d))
EOF_PY

	l_devrun_start

	BATCH_ROOT="${g_root}/devrun" "${g_batch}" release "${l_e1},${l_e2}" >/dev/null 2>&1

	l_n=0
	while [ "${l_n}" -lt 25 ] ; do
		[ -f "${g_root}/devrun/ran.same" ] \
			&& BATCH_ROOT="${g_root}/devrun" "${g_batch}" show /all 2>/dev/null | grep "oldrecord" | grep -q "exit=-1" \
			&& break
		l_n=`expr ${l_n} + 1`
		sleep 0.4
	done

	kill "${l_spid}" 2>/dev/null
	wait "${l_spid}" 2>/dev/null

	[ -f "${g_root}/devrun/ran.same" ] && grep -q "SCRIPTDEV, entry ${l_e1}:" "${g_root}/devrun/log.txt"
	l_check $? "a script found under another device number on its own file system is run, as SCRIPTDEV"

	[ ! -f "${g_root}/devrun/ran.old" ] && grep -q "SCRIPTCHG, entry ${l_e2}:" "${g_root}/devrun/log.txt"
	l_check $? "a record without a file system still needs its device: SCRIPTCHG"
fi

#
#  The name of a job becomes part of the specification of its log, and that log is the one file the
#  controller opens while it still holds its privileges. A name carrying a path separator or a
#  parent reference would lead that open out of the log directory.
#
"${g_batch}" submit "${g_root}/scripts/ok.sh" "/NAME=../../escaped" > "${g_root}/esc.txt" 2>&1
l_sts1=$?

"${g_batch}" submit "${g_root}/scripts/ok.sh" "/NAME=a/b" > "${g_root}/esc2.txt" 2>&1
l_sts2=$?

[ "${l_sts1}" != "0" ] && grep -q "LOGSPEC" "${g_root}/esc.txt" \
	&& [ "${l_sts2}" != "0" ] && grep -q "LOGSPEC" "${g_root}/esc2.txt"
l_check $? "a job name that would lead the log out of its directory is refused"

#
#  No two conditions may share a number. A message is looked up by it, so a collision hands the
#  arguments of one message to the text of another - and a text expecting a string where a number
#  was passed takes the process down. It cost a crash in SYNC to learn.
#
l_dup=`grep -oE '[$]BATCH_COND\( *[0-9]+' "${g_srcdir}/src/batchmsg.h" \
	| grep -oE '[0-9]+' | sort -n | uniq -d | wc -l`

[ "${l_dup}" = "0" ]
l_check $? "no two conditions share a message number"

#
#  SHOW/MANAGER says whether anybody is minding the queue. A queue that stands still looks the same
#  whether the controller is busy, idle or gone.
#
"${g_batch}" show /manager > "${g_root}/mgr.txt" 2>&1
l_sts=$?

[ "${l_sts}" = "0" ] && grep -q "Job controller of queue" "${g_root}/mgr.txt" \
	&& grep -q "Job limit" "${g_root}/mgr.txt" \
	&& grep -q "pid " "${g_root}/mgr.txt"
l_check $? "SHOW/MANAGER reports the state of the job controller"

#
#  DELETE and RELEASE take a list of entries. Taking the first number and passing over the rest
#  without a word was the worst of the possible answers: the command reported success for the one
#  entry it did dispose of.
#
l_a=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=lista /HOLD 2>&1 \
	| sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`
l_b=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=listb /HOLD 2>&1 \
	| sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`
l_c=`"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=listc /HOLD 2>&1 \
	| sed -n 's/.*as entry \([0-9][0-9]*\).*/\1/p'`

"${g_batch}" delete "${l_a},${l_b},${l_c}" > "${g_root}/lst.txt" 2>&1
l_sts1=$?

l_gone=0
"${g_batch}" show /all 2>/dev/null | grep -q "lista" || l_gone=`expr ${l_gone} + 1`
"${g_batch}" show /all 2>/dev/null | grep -q "listb" || l_gone=`expr ${l_gone} + 1`
"${g_batch}" show /all 2>/dev/null | grep -q "listc" || l_gone=`expr ${l_gone} + 1`

"${g_batch}" delete "1,notanumber" > "${g_root}/lst2.txt" 2>&1
l_sts2=$?

[ "${l_sts1}" = "0" ] && [ "${l_gone}" = "3" ] \
	&& [ "${l_sts2}" != "0" ] && grep -q 'IVENTRY, "notanumber" does not name' "${g_root}/lst2.txt"
l_check $? "DELETE takes a list of entries and refuses an element that is not one"

#
#  A shell that ends because the command it ran was killed exits with 128 plus the signal. The job
#  did not die of a signal itself, so no other part of the display would say so, and 135 is not a
#  thing anyone knows by sight.
#
cat > "${g_root}/scripts/bus.sh" <<'EOF_BUS'
sh -c 'kill -BUS $$'
EOF_BUS

#  A controller of its own: the slots of the main one are taken by the long jobs of earlier checks
mkdir -p "${g_root}/busrun"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/busrun" >"${g_root}/busrun/log.txt" 2>&1 &
l_bpid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/busrun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

BATCH_ROOT="${g_root}/busrun" "${g_batch}" submit "${g_root}/scripts/bus.sh" /NAME=signalled \
	>/dev/null 2>&1

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	grep -q "128 + 7" "${g_root}/busrun/log.txt" && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

grep -q "128 + 7" "${g_root}/busrun/log.txt"
l_sts=$?

kill "${l_bpid}" 2>/dev/null
wait "${l_bpid}" 2>/dev/null

[ "${l_sts}" = "0" ]
l_check $? "an exit status above 128 is reported with the signal it implies"

#
#  Queues have limits of their own: jobs of one queue run in the order their priorities give, and
#  jobs of different queues run beside one another. A queue the controller was never told of is
#  refused at submission - a job placed in one nobody minds would wait for ever, and would look
#  exactly like a job waiting its turn.
#
mkdir -p "${g_root}/querun"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/querun" "/QUEUE=(SYS\$BATCH,slow:1,fast:3)" \
	>"${g_root}/querun/log.txt" 2>&1 &
l_qpid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/querun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

for l_i in 1 2 3 ; do
	BATCH_ROOT="${g_root}/querun" "${g_batch}" submit "${g_root}/scripts/long.sh" \
		"/NAME=s${l_i}" /QUEUE=slow >/dev/null 2>&1
	BATCH_ROOT="${g_root}/querun" "${g_batch}" submit "${g_root}/scripts/long.sh" \
		"/NAME=f${l_i}" /QUEUE=fast >/dev/null 2>&1
done

sleep 2

l_slow=`BATCH_ROOT="${g_root}/querun" "${g_batch}" show /all 2>/dev/null \
	| grep -c "s[0-9] *Executing"`
l_fast=`BATCH_ROOT="${g_root}/querun" "${g_batch}" show /all 2>/dev/null \
	| grep -c "f[0-9] *Executing"`

BATCH_ROOT="${g_root}/querun" "${g_batch}" submit "${g_root}/scripts/ok.sh" /QUEUE=nowhere \
	>"${g_root}/noque.txt" 2>&1
l_sts=$?

#
#  A paused queue starts nothing, and its entries are not disturbed: that is what pausing is for.
#  SHOW/QUEUES carries the table in the same reply as the state of the controller, so the two cannot
#  disagree. Pausing withholds the work of everybody who uses the queue, so it is granted to the
#  privileged user alone; anybody else is refused and the queue stays as it was.
#
if [ "`id -u`" = "0" ] ; then
	BATCH_ROOT="${g_root}/querun" "${g_batch}" queue slow /PAUSE >/dev/null 2>&1

	BATCH_ROOT="${g_root}/querun" "${g_batch}" submit "${g_root}/scripts/long.sh" \
		/NAME=paused /QUEUE=slow >/dev/null 2>&1
	sleep 2

	l_state=`BATCH_ROOT="${g_root}/querun" "${g_batch}" show /all 2>/dev/null \
		| awk '/paused/ { print $3 }'`
	l_shown=`BATCH_ROOT="${g_root}/querun" "${g_batch}" show /queues 2>/dev/null \
		| awk '/^ slow/ { print $NF }'`

	[ "${l_state}" = "Pending" ] && [ "${l_shown}" = "paused" ]
	l_check $? "a paused queue starts nothing and says so in SHOW/QUEUES"
else
	BATCH_ROOT="${g_root}/querun" "${g_batch}" queue slow /PAUSE >"${g_root}/nopause.txt" 2>&1
	l_psts=$?

	l_shown=`BATCH_ROOT="${g_root}/querun" "${g_batch}" show /queues 2>/dev/null \
		| awk '/^ slow/ { print $NF }'`

	[ "${l_psts}" != "0" ] && grep -q "NOPRIVQUE" "${g_root}/nopause.txt" && [ "${l_shown}" = "open" ]
	l_check $? "a queue is not paused by anybody but the privileged user"
fi

kill "${l_qpid}" 2>/dev/null
wait "${l_qpid}" 2>/dev/null

[ "${l_slow}" = "1" ] && [ "${l_fast}" = "3" ] \
	&& [ "${l_sts}" != "0" ] && grep -q "NOSUCHQUE" "${g_root}/noque.txt"
l_check $? "each queue has a limit of its own, and an unknown queue is refused"


#
#  The file of the queue states, queues.dat, is read whatever became of the journal, by lines of any
#  length, the last one with or without its LF. A pause it records is the decision of the privileged
#  user and is never lost to the reading: with no journal at all it was lost at start (and the next
#  save wrote the loss over it); a line over 95 characters was cut in two and its rest read as a
#  queue of its own; a last line without its LF was not read. A line too long to be read whole may
#  have been cut within a field, so its queue is restored paused - here "long", whose flag is a 1
#  after a hundred zeros, and which read as open when cut after the zeros.
#
mkdir -p "${g_root}/qsrun"

{
	printf 'slow 1 1'
	printf '%100s' ''
	printf 'ghost 2 0\nlong 4 '
	printf '0%.0s' $(seq 1 100)
	printf '1\nfast 3 1'
} > "${g_root}/qsrun/queues.dat"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/qsrun" >"${g_root}/qsrun/log.txt" 2>&1 &
l_spid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/qsrun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

BATCH_ROOT="${g_root}/qsrun" "${g_batch}" show /queues >"${g_root}/qsrun/queues.txt" 2>&1

grep -q "^ slow  *1 .* paused$" "${g_root}/qsrun/queues.txt" \
	&& grep -q "^ long  *4 .* paused$" "${g_root}/qsrun/queues.txt" \
	&& grep -q "^ fast  *3 .* paused$" "${g_root}/qsrun/queues.txt" \
	&& ! grep -q "ghost" "${g_root}/qsrun/queues.txt" \
	&& [ "`grep -c QUELINELONG "${g_root}/qsrun/log.txt"`" = "2" ]
l_check $? "queues.dat is read with no journal, a long line is one queue and kept paused, a last line needs no LF"

#
#  A range is applied to the entries the queue holds, not to every number in it: 1-4294967295 was
#  some four thousand million requests. It ends at once and takes every entry; a range that holds
#  none is said to, and the command fails; a single number is still asked after as it is.
#
for l_i in 1 2 3 ; do
	BATCH_ROOT="${g_root}/qsrun" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD /QUEUE=slow \
		>/dev/null 2>&1
done

BATCH_ROOT="${g_root}/qsrun" timeout 20 "${g_batch}" delete 1-4294967295 /NOCONFIRM \
	>"${g_root}/qsrun/range.txt" 2>&1
l_sts=$?

BATCH_ROOT="${g_root}/qsrun" "${g_batch}" delete 10-20 /NOCONFIRM >"${g_root}/qsrun/none.txt" 2>&1
l_nsts=$?

BATCH_ROOT="${g_root}/qsrun" "${g_batch}" delete 15 /NOCONFIRM >"${g_root}/qsrun/one.txt" 2>&1
l_osts=$?

l_left=`BATCH_ROOT="${g_root}/qsrun" "${g_batch}" show /all 2>/dev/null | grep -c "Holding"`

kill "${l_spid}" 2>/dev/null
wait "${l_spid}" 2>/dev/null

[ "${l_sts}" = "0" ] && [ "`grep -c ENTDELETED "${g_root}/qsrun/range.txt"`" = "3" ] && [ "${l_left}" = "0" ] \
	&& [ "${l_nsts}" != "0" ] && grep -q "NOENTRANGE, no queue entry lies within 10-20" "${g_root}/qsrun/none.txt" \
	&& [ "${l_osts}" != "0" ] && grep -q "NOSUCHENT" "${g_root}/qsrun/one.txt"
l_check $? "a range of entries acts on the entries there are, and one that holds none is NOENTRANGE"


#
#  queues.dat is written as the journal is: to queues.tmp, flushed and renamed over it. Written in
#  place, truncated first, a save that failed half way - a full disk, a crash - left it cut short,
#  and a last line cut within its paused flag brought a paused queue back open. A save that fails
#  now leaves the old file whole and no temporary file behind.
#
#  l_qs_start root [variable=value ...] - starts a job controller of its own on the root, with the
#  environment given, and waits for its socket; the process is l_qspid.
#
l_qs_start ()
{
	local l_r="$1" l_n=0

	shift
	env "$@" "${g_batchd}" /FOREGROUND "/ROOT=${l_r}" >"${l_r}/log.txt" 2>&1 &
	l_qspid=$!

	while [ "${l_n}" -lt 50 ] ; do
		[ -S "${l_r}/batch.sock" ] && return 0
		l_n=`expr ${l_n} + 1`
		sleep 0.1
	done

	return 1
}

#
#  l_qs_wait file pattern - waits up to five seconds for a pattern to appear in a file.
#
l_qs_wait ()
{
	local l_n=0

	while [ "${l_n}" -lt 50 ] ; do
		grep -q "$2" "$1" 2>/dev/null && return 0
		l_n=`expr ${l_n} + 1`
		sleep 0.1
	done

	return 1
}

l_qs_stop ()
{
	kill "${l_qspid}" 2>/dev/null
	wait "${l_qspid}" 2>/dev/null
}

#
#  A queues.tmp that cannot be opened for writing - a directory here, which no user may open so,
#  root included: the save is refused, queues.dat is not touched, the journal is still written.
#
g_qs="${g_root}/qtrun"
mkdir -p "${g_qs}/queues.tmp"
printf 'slow 2 1\nfast 3 0\n' > "${g_qs}/queues.dat"
cp "${g_qs}/queues.dat" "${g_qs}/queues.orig"

l_qs_start "${g_qs}"
BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
l_qs_wait "${g_qs}/log.txt" "OPENOUT.*queues.tmp"
l_sts=$?
l_qs_stop

[ "${l_sts}" = "0" ] && cmp -s "${g_qs}/queues.dat" "${g_qs}/queues.orig" && [ -s "${g_qs}/journal.dat" ]
l_check $? "a save of queues.dat that cannot open queues.tmp leaves queues.dat as it was"

if [ -n "${g_fault}" ] && [ -f "${g_fault}" ] ; then
	#
	#  A write that fails half way: cut short at byte 10, then ENOSPC, while the flag file exists.
	#  queues.dat stays as it was and queues.tmp is gone; once the disk "has room" again the next
	#  save goes through and keeps what the file held.
	#
	g_qs="${g_root}/qwrun"
	mkdir -p "${g_qs}"
	printf 'slow 2 1\nfast 3 0\n' > "${g_qs}/queues.dat"
	cp "${g_qs}/queues.dat" "${g_qs}/queues.orig"
	touch "${g_qs}/fault.flag"

	l_qs_start "${g_qs}" LD_PRELOAD="${g_fault}" BATCH_FAULT_FLAG="${g_qs}/fault.flag" BATCH_FAULT_WRITE=10 \
		ASAN_OPTIONS="${ASAN_OPTIONS:+${ASAN_OPTIONS}:}verify_asan_link_order=0"
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/log.txt" "WRITEERR.*queues.tmp"
	l_sts=$?

	cmp -s "${g_qs}/queues.dat" "${g_qs}/queues.orig" && [ ! -e "${g_qs}/queues.tmp" ]
	l_kept=$?

	rm -f "${g_qs}/fault.flag"
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/queues.dat" '^SYS\$BATCH '
	l_qs_stop

	[ "${l_sts}" = "0" ] && [ "${l_kept}" = "0" ] && grep -q "^slow 2 1$" "${g_qs}/queues.dat" \
		&& grep -q "^fast 3 0$" "${g_qs}/queues.dat" && [ ! -e "${g_qs}/queues.tmp" ] \
		&& ! cmp -s "${g_qs}/queues.dat" "${g_qs}/queues.orig"
	l_check $? "a save of queues.dat whose write fails half way leaves queues.dat whole, the next one goes through"

	#
	#  A read of queues.dat that fails at start within the name of queue "late", while the flag
	#  file exists. The queues before it are restored; the cut line ("la") adds no queue; "late"
	#  holds an entry, so it is made up paused with the default limit; "tail" is not known. The
	#  file is not written over with the part that was read (QUENOSAVE); once it reads whole
	#  (QUEREREAD) "tail" is added and "late" takes its limit and open state from its line, and
	#  the next save keeps them.
	#
	g_qs="${g_root}/qrrun"
	mkdir -p "${g_qs}"
	printf 'slow 2 1\nfast 3 0\nlate 4 0\ntail 5 1\n' > "${g_qs}/queues.dat"

	l_qs_start "${g_qs}"
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD /QUEUE=late >/dev/null 2>&1
	l_qs_stop

	cp "${g_qs}/queues.dat" "${g_qs}/queues.orig"
	l_off=`grep -b '^late ' "${g_qs}/queues.dat" | cut -d: -f1`
	l_off=`expr ${l_off:-0} + 2`
	touch "${g_qs}/fault.flag"

	l_qs_start "${g_qs}" LD_PRELOAD="${g_fault}" BATCH_FAULT_FLAG="${g_qs}/fault.flag" BATCH_FAULT_READ="${l_off}" \
		ASAN_OPTIONS="${ASAN_OPTIONS:+${ASAN_OPTIONS}:}verify_asan_link_order=0"
	BATCH_ROOT="${g_qs}" "${g_batch}" show /queues >"${g_qs}/before.txt" 2>&1
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/log.txt" "QUENOSAVE"
	l_sts=$?

	cmp -s "${g_qs}/queues.dat" "${g_qs}/queues.orig"
	l_kept=$?

	rm -f "${g_qs}/fault.flag"
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/log.txt" "QUEREREAD"
	l_qs_wait "${g_qs}/queues.dat" '^late 4 0$'
	BATCH_ROOT="${g_qs}" "${g_batch}" show /queues >"${g_qs}/after.txt" 2>&1
	l_qs_stop

	[ "${l_sts}" = "0" ] && [ "${l_kept}" = "0" ] && grep -q "IOERR" "${g_qs}/log.txt" \
		&& grep -q "^ fast " "${g_qs}/before.txt" && grep -q "^ late .* paused$" "${g_qs}/before.txt" \
		&& ! grep -q "^ tail " "${g_qs}/before.txt" && ! grep -q "^ la " "${g_qs}/before.txt" \
		&& grep -q "^slow 2 1$" "${g_qs}/queues.dat" && grep -q "^fast 3 0$" "${g_qs}/queues.dat" \
		&& grep -q "^late 4 0$" "${g_qs}/queues.dat" && grep -q "^tail 5 1$" "${g_qs}/queues.dat" \
		&& ! grep -q "^la " "${g_qs}/queues.dat" \
		&& grep -q "^ late  *4 .* open$" "${g_qs}/after.txt" && grep -q "^ tail  *5 .* paused$" "${g_qs}/after.txt"
	l_check $? "a queues.dat a failed read cut short is not written over, and keeps its queues once it reads whole"

	#
	#  A read that fails within a field of a queue the table holds - the default queue, its limit
	#  cut: the queue is paused in doubt, and gets its pause back from its line once the file reads
	#  whole; a forced pause is not written there for good.
	#
	g_qs="${g_root}/qfrun"
	mkdir -p "${g_qs}"
	printf 'SYS$BATCH 16 0\nslow 2 1\ntail 5 1\n' > "${g_qs}/queues.dat"
	touch "${g_qs}/fault.flag"

	l_qs_start "${g_qs}" LD_PRELOAD="${g_fault}" BATCH_FAULT_FLAG="${g_qs}/fault.flag" BATCH_FAULT_READ=11 \
		ASAN_OPTIONS="${ASAN_OPTIONS:+${ASAN_OPTIONS}:}verify_asan_link_order=0"
	BATCH_ROOT="${g_qs}" "${g_batch}" show /queues >"${g_qs}/before.txt" 2>&1
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/log.txt" "QUENOSAVE"
	rm -f "${g_qs}/fault.flag"
	BATCH_ROOT="${g_qs}" "${g_batch}" submit "${g_root}/scripts/ok.sh" /HOLD >/dev/null 2>&1
	l_qs_wait "${g_qs}/log.txt" "QUEREREAD"
	l_qs_wait "${g_qs}/queues.dat" '^tail 5 1$'
	BATCH_ROOT="${g_qs}" "${g_batch}" show /queues >"${g_qs}/after.txt" 2>&1
	l_qs_stop

	grep -q '^ SYS\$BATCH .* paused$' "${g_qs}/before.txt" && grep -q '^SYS\$BATCH [0-9]* 0$' "${g_qs}/queues.dat" \
		&& grep -q '^ SYS\$BATCH .* open$' "${g_qs}/after.txt" && grep -q "^slow 2 1$" "${g_qs}/queues.dat"
	l_check $? "a known queue a failed read cut within a field is paused in doubt and gets its pause back"
else
	echo "%BATCH-I-SMOKE, no fault module, the checks of a failed read and write of queues.dat are passed over"
fi


#
#  A qualifier is /name or --name, and nothing else. The single hyphen was withdrawn by the CLI
#  services, and this utility must agree with them: were an argument taken for a qualifier here and
#  refused as a name there, the diagnostic would speak of something the user did not write.
#
A=`"${g_batch}" submit "${g_root}/scripts/ok.sh" /NAME=slashform 2>&1`
B=`"${g_batch}" submit "${g_root}/scripts/ok.sh" --NAME=gnuform 2>&1`
C=`"${g_batch}" submit "${g_root}/scripts/ok.sh" -NAME=hyphen 2>&1`
l_sts=$?

echo "${A}" | grep -q "slashform" && echo "${B}" | grep -q "gnuform" \
	&& [ "${l_sts}" != "0" ] && echo "${C}" | grep -q "EXTRAPARM"
l_check $? "a qualifier is /name or --name, and a lone hyphen is an ordinary value"

#
#  PURGE removes the entries of jobs that have finished and leaves alone what has not. Confirmation
#  is asked where /CONFIRM asks for it and only at a terminal (script(1) gives it one), and anything
#  but a word beginning with Y is a refusal: the operation cannot be undone, and silence is not
#  consent. Redirected input is taken as confirmed: /CONFIRM asks nothing there (X.02-03ECO06).
#
#  A controller of its own: the slots of the main one are taken by the long jobs of earlier checks
mkdir -p "${g_root}/pgrun"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/pgrun" >"${g_root}/pgrun/log.txt" 2>&1 &
l_ppid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/pgrun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

export BATCH_ROOT="${g_root}/pgrun"

"${g_batch}" submit "${g_root}/scripts/fail.sh" /NAME=purgeme >/dev/null 2>&1
l_wait_for "purgeme .*exit=" show /all

"${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=purgestay /HOLD >/dev/null 2>&1
l_wait_for "purgestay" show /all

printf 'n\n' | script -qec "'${g_batch}' purge /QUEUE=nosuchq" /dev/null > "${g_root}/pg0.txt" 2>&1
printf 'n\n' | script -qec "'${g_batch}' purge /CONFIRM" /dev/null > "${g_root}/pg1.txt" 2>&1
l_kept=`"${g_batch}" show /all 2>/dev/null | grep -c "purgeme"`

"${g_batch}" purge /CONFIRM < /dev/null > "${g_root}/pg2.txt" 2>&1
l_gone=`"${g_batch}" show /all 2>/dev/null | grep -c "purgeme"`
l_stay=`"${g_batch}" show /all 2>/dev/null | grep -c "purgestay"`

kill "${l_ppid}" 2>/dev/null
wait "${l_ppid}" 2>/dev/null
export BATCH_ROOT="${g_root}"

! grep -q "y/N" "${g_root}/pg0.txt" \
	&& grep -q "NOTCONF" "${g_root}/pg1.txt" && [ "${l_kept}" = "1" ] \
	&& grep -q "PURGED" "${g_root}/pg2.txt" && ! grep -q "y/N" "${g_root}/pg2.txt" \
	&& [ "${l_gone}" = "0" ] && [ "${l_stay}" = "1" ]
l_check $? "PURGE removes what has finished, spares what has not, asks nothing at a terminal without /CONFIRM, honours a refusal there with it, asks nothing of redirected input"

#
#  SET ENTRY alters a queued job in place. The entry keeps its number; the priority, the name and the
#  start time change; /NOAFTER clears a time and /NOHOLD lets a held job go; an executing job admits
#  only what concerns its disposition afterwards, a retained one nothing; and a command that names no
#  attribute is refused before anything is sent.
#
#  A controller of its own, as for PURGE: the slots of the main one are taken by earlier checks.
#
mkdir -p "${g_root}/serun"

"${g_batchd}" /FOREGROUND "/ROOT=${g_root}/serun" >"${g_root}/serun/log.txt" 2>&1 &
l_spid=$!

l_n=0
while [ "${l_n}" -lt 25 ] ; do
	[ -S "${g_root}/serun/batch.sock" ] && break
	l_n=`expr ${l_n} + 1`
	sleep 0.4
done

export BATCH_ROOT="${g_root}/serun"

l_ent=$("${g_batch}" submit "${g_root}/scripts/long.sh" /NAME=setme /HOLD 2>/dev/null \
		| sed -n 's/.*entry \([0-9]*\).*/\1/p')
"${g_batch}" submit "${g_root}/scripts/fail.sh" /NAME=setdone >/dev/null 2>&1
l_wait_for "setdone .*exit=" show /all

"${g_batch}" set entry "${l_ent}" /PRIORITY=200 /NAME=renamed '/AFTER=+1-' > "${g_root}/se1.txt" 2>&1
"${g_batch}" show "${l_ent}" /all /full > "${g_root}/se2.txt" 2>&1

l_ok=0
grep -q "ENTMODIFIED, entry ${l_ent} modified: priority=200, after=.*, name=renamed" "${g_root}/se1.txt" \
	&& grep -q "job renamed" "${g_root}/se2.txt" && grep -q "Priority ......... 200" "${g_root}/se2.txt" \
	&& grep -q "Holding" "${g_root}/se2.txt" && grep -q "Not before" "${g_root}/se2.txt" && l_ok=1

#  /HOLD /NOAFTER: the time goes and the job stays held; /NOHOLD alone then lets it go
"${g_batch}" set entry "${l_ent}" /HOLD /NOAFTER > "${g_root}/se3.txt" 2>&1
"${g_batch}" show "${l_ent}" /all /full > "${g_root}/se4.txt" 2>&1
"${g_batch}" set entry "${l_ent}" /NOHOLD > "${g_root}/se5.txt" 2>&1
l_wait_for "renamed .*Executing" show /all

grep -q "modified: noafter, hold" "${g_root}/se3.txt" && grep -q "Holding" "${g_root}/se4.txt" \
	&& ! grep -q "Not before" "${g_root}/se4.txt" && grep -q "modified: nohold" "${g_root}/se5.txt" \
	|| l_ok=0

#  Executing: the priority is refused and the retention accepted; retained: everything refused
"${g_batch}" set entry "${l_ent}" /PRIORITY=5 > "${g_root}/se6.txt" 2>&1
"${g_batch}" set entry "${l_ent}" /RETAIN=ALWAYS /NOKEEP > "${g_root}/se7.txt" 2>&1
l_done=`"${g_batch}" show /all 2>/dev/null | sed -n 's/^ *\([0-9]*\) *setdone .*/\1/p'`
"${g_batch}" set entry "${l_done}" /PRIORITY=5 > "${g_root}/se8.txt" 2>&1
"${g_batch}" set entry "${l_ent}" > "${g_root}/se9.txt" 2>&1

grep -q "NOTMODIFIABLE" "${g_root}/se6.txt" && grep -q "modified: retain=always, nokeep" "${g_root}/se7.txt" \
	&& grep -q "NOTMODIFIABLE" "${g_root}/se8.txt" && grep -q "NOTHINGSET" "${g_root}/se9.txt" \
	&& cat "${g_root}/serun/log.txt" "${g_root}/serun/batchd.log" 2>/dev/null | grep -q "entry ${l_ent} is Executing" \
	&& cat "${g_root}/serun/log.txt" "${g_root}/serun/batchd.log" 2>/dev/null | grep -q "entry ${l_done} is Retained" \
	|| l_ok=0

kill "${l_spid}" 2>/dev/null
wait "${l_spid}" 2>/dev/null
export BATCH_ROOT="${g_root}"

[ "${l_ok}" = "1" ]
l_check $? "SET ENTRY alters a queued job in place and honours the state of the job"

#
#  The three help libraries are to hold the same topics. A translation falls behind silently: the
#  command answers, in the wrong language, and nobody notices until somebody reads it. The names of
#  the topics are compared rather than their number - a count agrees just as readily when one
#  library has gained a topic and another has lost one.
#
#  Only the keys are compared, and only their spelling: a topic is named the same in every language
#  because it is the word the user types.
#
for l_lang in rus fra ; do
	sed -n 's/^#\{1,2\} \([^ ]*\).*/\1/p' "${g_srcdir}/doc/batch_help.md" | sort > "${g_root}/keys.en"
	sed -n 's/^#\{1,2\} \([^ ]*\).*/\1/p' "${g_srcdir}/doc/batch_help_${l_lang}.md" | sort \
		> "${g_root}/keys.${l_lang}"

	if ! cmp -s "${g_root}/keys.en" "${g_root}/keys.${l_lang}" ; then
		echo "%BATCH-E-SMOKE, doc/batch_help_${l_lang}.md does not hold the topics of the English one:"
		diff "${g_root}/keys.en" "${g_root}/keys.${l_lang}" | head -10
		g_fail=1
	fi
done

[ "${g_fail}" = "0" ]
l_check $? "the three help libraries hold the same topics"

#
#  And the manuals are to speak of the same things. Their prose is not compared - a translation is
#  not a transliteration, and the French says in four lines what the English says in six - but the
#  names a reader looks up must be in all three: every command, and every condition mnemonic of the
#  message reference. A manual that has fallen behind is missing a name, not a paragraph.
#
for l_lang in rus fra ; do
	l_missing=""

	for l_name in SUBMIT SHOW DELETE RELEASE PURGE SYNC QUEUE ANALYZE "SET ENTRY" \
			PURGED NOTCONF NOSUCHQUE SCRIPTCHG SCRIPTDEV QUEORPHAN SYNCFAIL SYNCTMO \
			ENTMODIFIED NOTMODIFIABLE NOTHINGSET NOPRIVQUE NOENTRANGE QUELINELONG ; do
		grep -q "${l_name}" "${g_srcdir}/doc/batch_users_guide_${l_lang}.md" \
			|| l_missing="${l_missing} ${l_name}"
	done

	if [ -n "${l_missing}" ] ; then
		echo "%BATCH-E-SMOKE, doc/batch_users_guide_${l_lang}.md does not speak of:${l_missing}"
		g_fail=1
	fi
done

[ "${g_fail}" = "0" ]
l_check $? "the three User's Guides speak of the same commands and conditions"

#
#  Diagnostics are rendered by the FAO engine, which does not know a printf conversion and prints it
#  as it stands. Nothing compiles the texts against their calls, so a conversion left behind shows
#  only when the message is issued, as IVENTRY once printed "%s". The table, the message reference
#  of the English and Russian manuals (the French one names the values in words) and the call sites
#  are looked at; a !%S, !%D or !%T of the FAO engine is not a printf conversion.
#
g_pct='(^|[^!%])%[-+ #0-9.]*(ll|l|z|h)?[sdiuxXc]'

grep -nE "^[[:space:]]*\\\$MSGREC\(.*${g_pct}" "${g_srcdir}/src/batchmsg.c" > "${g_root}/fao.txt"

for l_lang in "" _rus ; do
	sed -n '/^## 6\.3 /,/^## [0-9]/p' "${g_srcdir}/doc/batch_users_guide${l_lang}.md" \
		| grep -nE "^    [^*].*${g_pct}" | sed "s|^|batch_users_guide${l_lang}.md:|" >> "${g_root}/fao.txt"
done

grep -nE '[$](PUTMSG|PUTMSGD|LOG|LOGD)[[:space:]]*\(|__util[$](putmsg|putmsgd|log|logd)[[:space:]]*\(' \
	"${g_srcdir}"/src/*.c "${g_srcdir}"/src/*.h | grep -vE ':[0-9]+:[*][*]' >> "${g_root}/fao.txt"

if [ -s "${g_root}/fao.txt" ] ; then
	echo "%BATCH-E-SMOKE, a message is not written for the FAO engine:"
	head -10 "${g_root}/fao.txt"
	g_fail=1
fi

[ "${g_fail}" = "0" ]
l_check $? "every message text is an FAO control string and is issued by \$PUTMSG_FAO"

if [ "${g_fail}" = "0" ] ; then
	echo "%BATCH-S-SMOKE, every check passed"
else
	echo "%BATCH-F-SMOKE, discrepancies were found, log: ${g_root}/batchd.log"
	cat "${g_root}/batchd.log"
fi

exit "${g_fail}"
