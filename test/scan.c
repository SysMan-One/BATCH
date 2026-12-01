/*
**++
**  MODULE:		test/scan.c
**  IDENT:		X.02-03ECO03
**  REV:		02.03.03
**
**  FACILITY:		BATCH
**
**  ABSTRACT:		Differential test of the text parsing that moved to the $SCAN_FAO of StarLet 1.9.1
**			(UTIL.C X.02-03). For every converted site the code it replaced is copied here
**			verbatim and run beside the new routine over two corpora:
**
**			  legitimate	what a user, the CLI services or the controller itself writes:
**					the results must be IDENTICAL;
**			  hostile	sign, a bare "0x", blanks, empty fields, overflow, junk tails, embedded
**					NUL, overlong text: the new routine must refuse, and where the old
**					code accepted, the case is listed as an intended change.
**
**			A CLI$K_NUM qualifier is decimal, octal or hex (base 0, as the CLI services check
**			it): there the meaning compared is that of base 0, not that of ATOI.
**
**			Out-of-bounds accesses are found only in a build with -fsanitize=address,undefined
**			against a StarLet built the same way; the ordinary build does not look for them.
**			The program prints %BATCH-E-SCANTEST for a discrepancy and %BATCH-S-SCANTEST at the
**			end when there is none; CTest fails it on %BATCH-[EF]-SCANTEST.
**
**  AUTHOR:		StarLet Squad and Ruslan R. Laishev (AKA: BadAss SysMan)
**
**  CREATION DATE:	29-NOV-2026
**
**  MODIFICATION HISTORY:
**
**	29-NOV-2026	RRL	X.02-03	Initial revision.
**
**	 1-DEC-2026	RRL	X.02-03ECO03	t_etcnum: a smoke test of UTIL$GETPW over the host's /etc/passwd (S_ETC_NUM is static, its refusals are not reached).
**--
*/

#include	<stdio.h>
#include	<stdlib.h>
#include	<string.h>
#include	<limits.h>
#include	<errno.h>
#include	<sched.h>

#include	"batchdef.h"

static	int	s_cases, s_fails, s_intended;

#define	$FAIL(...)	do { printf("%%BATCH-E-SCANTEST, " __VA_ARGS__); printf("\n"); s_fails++; } while (0)
#define	$INTENDED(site, in, old)	do { printf("  intended: %-10s %-28s old accepted (%s), new refuses\n", site, in, old); s_intended++; } while (0)

/*
**  ---------------------------------------------------------------------------------------------
**  The old code, verbatim (BATCH X.02-02ECO07), each wrapped in a function of its own.
**  ---------------------------------------------------------------------------------------------
*/

/* UTIL.C UTIL$PARSE_TIME, the delta branch up to the text handed to UTIL$BINTIM */
static	int	old_delta (const char *a_str, char *l_conv, size_t a_convsz)
{
char		l_work [64], *l_dash, *l_fld [4], *l_sav;
int		l_hh, l_mm, l_ss, l_i, l_n, l_days;

	if ( *a_str == '+' )
		{
		if ( $IS_FAILURE(util$mkfspec(l_work, sizeof(l_work), "!AZ",
					(const fao_prm_t []) { (fao_prm_t) (a_str + 1) }, 1)) )
			return	BATCH$_INVTIME;
		l_days	= 0;
		l_sav	= l_work;
		l_dash	= strchr(l_work, '-');

		if ( l_dash )
			{
			*l_dash	= '\0';
			l_days	= atoi(l_work);
			l_sav	= l_dash + 1;
			}

		for ( l_i = 0; l_i < 4; l_i++ )
			l_fld[l_i] = NULL;

		l_n = 0;

		while ( (l_n < 3) && (l_sav) )
			{
			l_fld[l_n++] = l_sav;
			l_sav = strchr(l_sav, ':');

			if ( l_sav )
				*l_sav++ = '\0';
			}

		l_hh = (l_n > 0) ? atoi(l_fld[0]) : 0;
		l_mm = (l_n > 1) ? atoi(l_fld[1]) : 0;
		l_ss = (l_n > 2) ? atoi(l_fld[2]) : 0;

		if ( $IS_FAILURE(util$mkfspec(l_conv, a_convsz, "!SL !SL:!2ZL:!2ZL",
					(const fao_prm_t []) { (fao_prm_t) l_days, (fao_prm_t) l_hh,
								(fao_prm_t) l_mm, (fao_prm_t) l_ss }, 4)) )
			return	BATCH$_INVTIME;

		return	BATCH$_NORMAL;
		}

	return	BATCH$_INVTIME;
}

/* UTIL.C UTIL$PARSE_CPULIST */
static	int	old_parse_cpulist (const char *a_str, cpu_set_t *a_set, int *a_count)
{
cpu_set_t	l_set;
const char *	l_p;
long		l_lo, l_hi, l_i;
char *		l_end;
int		l_n;

	if ( (!a_str) || (!*a_str) )
		return	BATCH$_IVCPU;

	CPU_ZERO(&l_set);
	l_n	= 0;
	l_p	= a_str;

	while ( *l_p )
		{
		l_lo = strtol(l_p, &l_end, 10);

		if ( (l_end == l_p) || (l_lo < 0) || (l_lo >= CPU_SETSIZE) )
			return	BATCH$_IVCPU;

		l_p	= l_end;
		l_hi	= l_lo;

		if ( *l_p == '-' )
			{
			l_hi = strtol(l_p + 1, &l_end, 10);

			if ( (l_end == l_p + 1) || (l_hi < l_lo) || (l_hi >= CPU_SETSIZE) )
				return	BATCH$_IVCPU;

			l_p = l_end;
			}

		for ( l_i = l_lo; l_i <= l_hi; l_i++ )
			{
			if ( !CPU_ISSET((int) l_i, &l_set) )
				l_n++;

			CPU_SET((int) l_i, &l_set);
			}

		if ( !*l_p )
			break;

		if ( *l_p != ',' )
			return	BATCH$_IVCPU;

		l_p++;
		}

	if ( !l_n )
		return	BATCH$_IVCPU;

	*a_set		= l_set;
	*a_count	= l_n;

	return	BATCH$_NORMAL;
}

/* BATCH.C S_BATCH$DO_ENTRYLIST, one element (after the parentheses, blanks and commas are gone) */
static	int	old_entry_elem (char *l_p, unsigned int *a_from, unsigned int *a_to)
{
char		*l_dash;
unsigned int	l_from, l_to;

		l_dash	= strchr(l_p + 1, '-');
		l_from	= (unsigned int) strtoul(l_p, NULL, 10);
		l_to	= (l_dash) ? (unsigned int) strtoul(l_dash + 1, NULL, 10) : l_from;

		if ( (!l_from) || (l_to < l_from) )
			return	BATCH$_IVENTRY;

	*a_from	= l_from;
	*a_to	= l_to;

	return	BATCH$_NORMAL;
}

/* BATCH.C S_BATCH$GET_QUALS /ENTRY and MAIN: the one entry of SHOW and SYNC, zero for none */
static	unsigned int	old_one_entry (const char *l_entlist)
{
	return	(unsigned int) strtoul(l_entlist, NULL, 10);
}

/* BATCHD.C S_BATCHD$QUE_LOAD, the parse of one line; returns 0 for a line skipped */
static	int	old_queline (char *l_line, char *l_name, size_t a_namesz, int *a_lim, int *a_pau)
{
int		l_lim, l_pau;

		l_name[0] = '\0';
		l_lim	= 0;
		l_pau	= 0;

		{
		char *	l_p = l_line;
		char *	l_w = l_name;

		while ( (*l_p == ' ') || (*l_p == '\t') )
			l_p++;

		while ( (*l_p) && (*l_p != ' ') && (l_w < l_name + a_namesz - 1) )
			*l_w++ = *l_p++;

		*l_w = '\0';

		if ( !l_name[0] )
			return	0;

		l_lim = (int) strtol(l_p, &l_p, 10);
		l_pau = (int) strtol(l_p, &l_p, 10);
		}

	*a_lim	= l_lim;
	*a_pau	= l_pau;

	return	1;
}

/* S_BATCHD$QUE_ADD: the limit a queue gets in the end */
static	int	s_effective_lim (int a_lim, int a_joblim)
{
	return	((a_lim < 1) || (a_lim > BATCH$K_MAXJOB)) ? a_joblim : a_lim;
}

/*
**  ---------------------------------------------------------------------------------------------
**  The sites, old against new.
**  ---------------------------------------------------------------------------------------------
*/

static	void	t_delta (void)
{
static const char *l_good [] = {
	"+1", "+0", "+:30", "+::15", "+1:", "+1::", "+1-", "+-2", "+1-02:00", "+1-02:00:00", "+0-00:00:00",
	"+7-0", "+2:30", "+01:05:09", "+10-23:59:59", "+0001-01", "+99:99:99", "+-", "+", "+:", "+::",
	"+365-00:00:01", "+2147483647", "+1-2147483647", "+0:2147483647", "+007-008:009:010", "+1-24:00",
	"+3-", "+:00:30", "+12:", "+-1", NULL };
static const char *l_bad [] = {
	"+1x", "+x", "+ 1", "+1 ", "+1:2:3:4", "+1:2:3:", "+1--2", "+1-2-3", "+1:30-5",
	"+2147483648", "+99999999999", "+1-+2", "+0x10", "+1:0x1", "+1:-1", "+1:+1", "+1:2 ", "+\t1",
	"+1;30", "+1.5", "+1-2:3:4:5", "+--5", "+1:30\r",
	"+12345678901234567890123456789012345678901234567890123456789012345678901234567890", NULL };
char	l_old [64], l_new [64];
int	l_os, l_ns;

	for ( int i = 0; l_good[i]; i++, s_cases++ )
		{
		l_os = old_delta(l_good[i], l_old, sizeof(l_old));
		l_ns = util$scan_delta(l_good[i] + 1, l_new, sizeof(l_new));

		if ( (!$IS_SUCCESS(l_os)) || (!$IS_SUCCESS(l_ns)) || (strcmp(l_old, l_new)) )
			$FAIL("delta \"%s\": old %s \"%s\", new %s \"%s\"", l_good[i], $IS_SUCCESS(l_os) ? "ok" : "refused",
				$IS_SUCCESS(l_os) ? l_old : "", $IS_SUCCESS(l_ns) ? "ok" : "refused", $IS_SUCCESS(l_ns) ? l_new : "");
		}

	for ( int i = 0; l_bad[i]; i++, s_cases++ )
		{
		l_os = old_delta(l_bad[i], l_old, sizeof(l_old));
		l_ns = util$scan_delta(l_bad[i] + 1, l_new, sizeof(l_new));

		if ( $IS_SUCCESS(l_ns) )
			$FAIL("delta \"%s\": new accepted \"%s\"", l_bad[i], l_new);
		else if ( l_ns != BATCH$_INVTIME )
			$FAIL("delta \"%s\": new returned %08X, not INVTIME", l_bad[i], (unsigned) l_ns);
		else if ( $IS_SUCCESS(l_os) )
			$INTENDED("delta", l_bad[i], l_old);
		}
}

static	void	t_cpulist (void)
{
static const char *l_good [] = {
	"0", "1", "0-3", "0-3,5,8-11", "5,3,1", "1,1,1", "0-0", "007", "0,", "3-3,", "1023", "0-1023", "1022-1023",
	"00000000000000000000000001", "0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15", "15-0000016", NULL };
static const char *l_bad [] = {
	"", ",", ",3", "3,,4", "-1", "+3", " 3", "3 ", "3-", "3-1", "1024", "0-1024", "3-+5", "3- 5", "0x3", "3x",
	"3;4", "3.4", "a", "99999999999999999999", "1-99999999999999999999", "3--5", "3-5-7", "\t1", NULL };
cpu_set_t	l_oset, l_nset;
int		l_ocnt, l_ncnt, l_os, l_ns;
char		l_oldtxt [16];

	for ( int i = 0; l_good[i]; i++, s_cases++ )
		{
		CPU_ZERO(&l_oset); CPU_ZERO(&l_nset); l_ocnt = l_ncnt = -1;
		l_os = old_parse_cpulist(l_good[i], &l_oset, &l_ocnt);
		l_ns = util$parse_cpulist(l_good[i], &l_nset, &l_ncnt);

		if ( (l_os != l_ns) || (!$IS_SUCCESS(l_ns)) || (l_ocnt != l_ncnt) || (!CPU_EQUAL(&l_oset, &l_nset)) )
			$FAIL("cpulist \"%s\": old %08X/%d, new %08X/%d", l_good[i], (unsigned) l_os, l_ocnt, (unsigned) l_ns, l_ncnt);
		}

	for ( int i = 0; l_bad[i]; i++, s_cases++ )
		{
		CPU_ZERO(&l_nset); l_ncnt = -1;
		l_os = old_parse_cpulist(l_bad[i], &l_oset, &l_ocnt);
		l_ns = util$parse_cpulist(l_bad[i], &l_nset, &l_ncnt);

		if ( l_ns != BATCH$_IVCPU )
			$FAIL("cpulist \"%s\": new returned %08X, not IVCPU", l_bad[i], (unsigned) l_ns);
		else if ( (l_ncnt != -1) || (CPU_COUNT(&l_nset)) )
			$FAIL("cpulist \"%s\": refused, but the outputs were written", l_bad[i]);
		else if ( $IS_SUCCESS(l_os) )
			{
			snprintf(l_oldtxt, sizeof(l_oldtxt), "%d cpu", l_ocnt);
			$INTENDED("cpulist", l_bad[i], l_oldtxt);
			}
		}
}

/*
**  The qualifier numbers: /TIMEOUT, /PRIORITY of BATCH, /JOB_LIMIT, /LOG_RETAIN and the limit of
**  /QUEUE=name:n of BATCHD. For the CLI$K_NUM ones the CLI services hand on what STRTOULL(base 0)
**  reads in full, a plus sign included, a minus sign or a blank refused; the old code took ATOI of
**  it, and BATCHD replaced a value outside the limits with the
**  default, as the manual says of /JOB_LIMIT and as the new code still does. What is compared is
**  the value the program goes on with.
*/
enum { QN$K_ASIS, QN$K_PRIO, QN$K_JOBLIM, QN$K_LOGKEEP };

static	long long	s_qn_effective (int a_kind, long long a_v, int *a_refused)
{
	*a_refused = 0;

	switch ( a_kind )
		{
		case	QN$K_PRIO:	if ( a_v > BATCH$K_MAXPRIO ) *a_refused = 1;			/* IVPRIO at once */
					return	a_v;
		case	QN$K_JOBLIM:	return	((a_v < 1) || (a_v > BATCH$K_MAXJOB)) ? BATCH$K_DEFJOBLIM : a_v;
		case	QN$K_LOGKEEP:	return	((a_v < 0) || (a_v > 3650)) ? 7 : a_v;
		default:		return	a_v;
		}
}

/*
**  What the CLI services hand on for a CLI$K_NUM qualifier: STRTOULL in base 0 read the text whole,
**  no '-' or blank first, no ERANGE (CLI_ROUTINES.C, __cli$validate). Returns 0 where they refuse.
*/
static	int	s_cli_num (const char *a_txt, unsigned long long *a_v)
{
char	*l_end = NULL;

	if ( (*a_txt == '-') || (*a_txt == ' ') || (*a_txt == '\t') )
		return	0;

	errno = 0;
	*a_v = strtoull(a_txt, &l_end, 0);

	return	!((errno == ERANGE) || (l_end == a_txt) || (l_end && *l_end));
}

static	void	t_qualnum (void)
{
static const struct {
	const char	*site;
	int		num0;			/* A CLI$K_NUM qualifier: UTIL$SCAN_NUM0, else UTIL$SCAN_UINT	*/
	uint32_t	lo, hi;			/* What the site scans for					*/
	int		kind;
	} l_site [] = {
	{ "/TIMEOUT",	1, 0, INT32_MAX, QN$K_ASIS },
	{ "/PRIORITY",	1, 0, UINT32_MAX, QN$K_PRIO },
	{ "/JOB_LIMIT",	1, 0, UINT32_MAX, QN$K_JOBLIM },
	{ "/LOG_RETAIN", 1, 0, UINT32_MAX, QN$K_LOGKEEP },
	{ "/QUEUE=n:",	0, 0, UINT32_MAX, QN$K_JOBLIM },
	};
static const char *l_dec [] = { "0", "1", "2", "7", "9", "16", "100", "200", "255", "256", "511", "512", "513", "3600", "3650", "3651",
	"86400", "2147483647", "2147483648", "4294967295", NULL };
/* Octal and hex: legitimate for a CLI$K_NUM qualifier, the value that of base 0 */
static const char *l_based [] = { "00", "010", "07", "0777", "01000", "0x0", "0x10", "0X10", "0xff", "0XFF", "0x1Ff", "0x200",
	"0x7fffffff", "0xffffffff", "037777777777", "0x00000000000000000000001", "0000000000000000000000000000000001", NULL };
static const char *l_bad [] = { "", "-1", "+5", " 5", "5 ", "010x", "12x", "x", "1.5", "1e3", "99999999999999999999",
	"4294967296", "4294967298", "18446744073709551617", "5\t", "0x", "0X", "0x-1", "0x+1", "0x 1", "08", "019", "0xg", "0x1g",
	"0x100000000", "040000000000", "0x10000000000000000", "+0x10", "0b1", NULL };
uint32_t		l_new;
size_t			l_pos;
int			l_ns, l_oref, l_nref, l_cli;
long long		l_oeff, l_neff;
unsigned long long	l_v;
char			l_oldtxt [64];

	for ( unsigned s = 0; s < sizeof(l_site) / sizeof(l_site[0]); s++ )
		{
		for ( int g = 0; g < 2; g++ )
			for ( int i = 0; (g ? l_based : l_dec)[i]; i++, s_cases++ )
				{
				const char *l_txt = (g ? l_based : l_dec)[i];

				/* The meaning: base 0 for a CLI$K_NUM qualifier, decimal for the string of /QUEUE */
				l_v	= (l_site[s].num0) ? strtoull(l_txt, NULL, 0) : strtoull(l_txt, NULL, 10);
				l_new	= 0xDEADBEEF;
				l_ns	= (l_site[s].num0) ? util$scan_num0(l_txt, strlen(l_txt), l_site[s].lo, l_site[s].hi, &l_new, &l_pos)
							   : util$scan_uint(l_txt, strlen(l_txt), l_site[s].lo, l_site[s].hi, &l_new, &l_pos);
				l_oeff	= s_qn_effective(l_site[s].kind, atoi(l_txt), &l_oref);

				if ( g && !l_site[s].num0 )
					{
					/* "0x10" in /QUEUE=slow:0x10 is no number; "010" is ten, as ATOI read it */
					if ( (l_txt[1] == 'x') || (l_txt[1] == 'X') )
						{
						if ( ($IS_SUCCESS(l_ns)) || (l_new != 0xDEADBEEF) )
							$FAIL("%s=%s: hex taken in a decimal field", l_site[s].site, l_txt);
						else if ( s_cli_num(l_txt, &l_v) )
							{
							snprintf(l_oldtxt, sizeof(l_oldtxt), "%lld", l_oeff);
							$INTENDED(l_site[s].site, l_txt, l_oldtxt);
							}

						continue;
						}
					}

				if ( (l_v < l_site[s].lo) || (l_v > l_site[s].hi) )
					{
					if ( ($IS_SUCCESS(l_ns)) || (l_new != 0xDEADBEEF) || (l_pos != 0) )
						$FAIL("%s=%s: out of the limits, new %08X %u at %zu", l_site[s].site, l_txt, (unsigned) l_ns, l_new, l_pos);
					else	{
						snprintf(l_oldtxt, sizeof(l_oldtxt), "%lld", l_oeff);
						$INTENDED(l_site[s].site, l_txt, l_oldtxt);
						}

					continue;
					}

				if ( (!$IS_SUCCESS(l_ns)) || (l_new != (uint32_t) l_v) || (l_pos != strlen(l_txt)) )
					{
					$FAIL("%s=%s: meant %llu, new %08X %u at %zu", l_site[s].site, l_txt, l_v, (unsigned) l_ns, l_new, l_pos);
					continue;
					}

				l_neff = s_qn_effective(l_site[s].kind, l_new, &l_nref);

				if ( l_nref )
					{
					snprintf(l_oldtxt, sizeof(l_oldtxt), "%lld, the default at SUBMIT", l_oeff);
					$INTENDED(l_site[s].site, l_txt, l_oldtxt);
					}
				else if ( l_oeff != l_neff )
					{
					/* Only octal and hex may differ from ATOI, which read them as decimal */
					if ( !g )
						$FAIL("%s=%s: old goes on with %lld, new with %lld", l_site[s].site, l_txt, l_oeff, l_neff);
					else	{
						snprintf(l_oldtxt, sizeof(l_oldtxt), "%lld (ATOI), now %lld as base 0", l_oeff, l_neff);
						printf("  changed:  %-10s %-28s old %s\n", l_site[s].site, l_txt, l_oldtxt);
						s_intended++;
						}
					}
				}

		for ( int i = 0; l_bad[i]; i++, s_cases++ )
			{
			l_new	= 0xDEADBEEF;
			l_ns	= (l_site[s].num0) ? util$scan_num0(l_bad[i], strlen(l_bad[i]), l_site[s].lo, l_site[s].hi, &l_new, &l_pos)
						   : util$scan_uint(l_bad[i], strlen(l_bad[i]), l_site[s].lo, l_site[s].hi, &l_new, &l_pos);
			l_cli	= s_cli_num(l_bad[i], &l_v);

			/* "08" and "019" are no octal, but they are decimal numbers in the decimal field of /QUEUE */
			if ( (!l_site[s].num0) && (*l_bad[i]) && (strspn(l_bad[i], "0123456789") == strlen(l_bad[i]))
				&& (strtoull(l_bad[i], NULL, 10) <= l_site[s].hi) )
				{
				if ( (!$IS_SUCCESS(l_ns)) || (l_new != (uint32_t) strtoull(l_bad[i], NULL, 10)) )
					$FAIL("%s=\"%s\": a decimal number refused, %08X", l_site[s].site, l_bad[i], (unsigned) l_ns);

				continue;
				}

			if ( ($IS_SUCCESS(l_ns)) || (l_new != 0xDEADBEEF) || (l_pos > strlen(l_bad[i])) )
				$FAIL("%s=\"%s\": new %08X %u at %zu", l_site[s].site, l_bad[i], (unsigned) l_ns, l_new, l_pos);
			else if ( (l_site[s].num0) && (l_cli) )
				{
				/* What the CLI services let through and BATCH now refuses: a plus sign, a value past 32 bits */
				snprintf(l_oldtxt, sizeof(l_oldtxt), "%d (ATOI)", atoi(l_bad[i]));
				$INTENDED(l_site[s].site, l_bad[i], l_oldtxt);
				}
			}
		}

	/* The column of a refusal: the byte not taken, or the start of a number out of range */
	{
	static const struct { const char *txt; size_t pos; } l_col [] = {
		{ "+5", 0 }, { "5 ", 1 }, { "0x 1", 2 }, { "010x", 3 }, { "08", 1 }, { "0x", 1 }, { "0x1g", 3 },
		{ "0x100000000", 0 }, { "0x10000000000000000", 0 }, { "040000000000", 0 }, { "99999999999999999999", 0 } };

	for ( unsigned i = 0; i < sizeof(l_col) / sizeof(l_col[0]); i++, s_cases++ )
		{
		l_pos	= 999;
		l_ns	= util$scan_num0(l_col[i].txt, strlen(l_col[i].txt), 0, UINT32_MAX, &l_new, &l_pos);

		if ( ($IS_SUCCESS(l_ns)) || (l_pos != l_col[i].pos) )
			$FAIL("num0 \"%s\": column %zu, expected %zu", l_col[i].txt, l_pos + 1, l_col[i].pos + 1);
		}
	}

	/* The value is counted by length: a NUL inside it is a byte that is not a digit */
	s_cases += 2;
	l_new = 0xDEADBEEF;

	if ( ($IS_SUCCESS(util$scan_uint("12\0" "3", 4, 0, UINT32_MAX, &l_new, &l_pos))) || (l_pos != 2) || (l_new != 0xDEADBEEF) )
		$FAIL("number with a NUL inside: accepted or pos %zu", l_pos);

	if ( ($IS_SUCCESS(util$scan_num0("0x1\0" "2", 5, 0, UINT32_MAX, &l_new, &l_pos))) || (l_pos != 3) || (l_new != 0xDEADBEEF) )
		$FAIL("hex number with a NUL inside: accepted or pos %zu", l_pos);
}

static	void	t_entry (void)
{
static const char *l_good [] = { "1", "17", "1-3", "3-3", "0001", "007-0010", "4294967295", "1-4294967295", "4294967294-4294967295",
	"100-200", NULL };
static const char *l_bad [] = { "", "0", "0-3", "-5", "+5", "5-", "5-3", "5x", "5-3x", "5-x", "x", "1--2", "1-2-3", "5 ", " 5",
	"0x10", "4294967296", "1-4294967296", "99999999999999999999", "5-+6", "notanumber", "5:6", NULL };
static const char *l_one_good [] = { "1", "17", "0017", "4294967295", NULL };
static const char *l_one_bad [] = { "0", "-1", "+1", "17,18", "(17)", "5x", "x", " 5", "4294967296", "1-3", NULL };
char		l_buf [64], l_oldtxt [32];
unsigned int	l_of, l_ot;
uint32_t	l_nf, l_nt;
size_t		l_pos;
int		l_os, l_ns;

	for ( int i = 0; l_good[i]; i++, s_cases++ )
		{
		snprintf(l_buf, sizeof(l_buf), "%s", l_good[i]);
		l_os = old_entry_elem(l_buf, &l_of, &l_ot);
		l_ns = util$scan_entry(l_good[i], &l_nf, &l_nt, &l_pos);

		if ( (!$IS_SUCCESS(l_os)) || (!$IS_SUCCESS(l_ns)) || (l_of != l_nf) || (l_ot != l_nt) )
			$FAIL("entry \"%s\": old %u-%u, new %08X %u-%u", l_good[i], l_of, l_ot, (unsigned) l_ns, l_nf, l_nt);
		}

	for ( int i = 0; l_bad[i]; i++, s_cases++ )
		{
		snprintf(l_buf, sizeof(l_buf), "%s", l_bad[i]);
		l_os = (l_bad[i][0]) ? old_entry_elem(l_buf, &l_of, &l_ot) : (int) BATCH$_IVENTRY;	/* old skipped an empty one */
		l_nf = l_nt = 0xDEADBEEF;
		l_ns = util$scan_entry(l_bad[i], &l_nf, &l_nt, &l_pos);

		if ( (l_ns != BATCH$_IVENTRY) || (l_nf != 0xDEADBEEF) || (l_nt != 0xDEADBEEF) || (l_pos > strlen(l_bad[i])) )
			$FAIL("entry \"%s\": new %08X %u-%u at %zu", l_bad[i], (unsigned) l_ns, l_nf, l_nt, l_pos);
		else if ( $IS_SUCCESS(l_os) )
			{
			snprintf(l_oldtxt, sizeof(l_oldtxt), "%u-%u", l_of, l_ot);
			$INTENDED("entry", l_bad[i], l_oldtxt);
			}
		}

	/* The one entry of SHOW and SYNC (BATCH.C S_BATCH$ONE_ENTRY scans it with these limits) */
	for ( int i = 0; l_one_good[i]; i++, s_cases++ )
		{
		l_nf = 0;
		l_ns = util$scan_uint(l_one_good[i], strlen(l_one_good[i]), 1, UINT32_MAX, &l_nf, NULL);

		if ( (!$IS_SUCCESS(l_ns)) || (l_nf != old_one_entry(l_one_good[i])) )
			$FAIL("one entry \"%s\": old %u, new %08X %u", l_one_good[i], old_one_entry(l_one_good[i]), (unsigned) l_ns, l_nf);
		}

	for ( int i = 0; l_one_bad[i]; i++, s_cases++ )
		{
		l_nf = 0xDEADBEEF;
		l_ns = util$scan_uint(l_one_bad[i], strlen(l_one_bad[i]), 1, UINT32_MAX, &l_nf, NULL);

		if ( ($IS_SUCCESS(l_ns)) || (l_nf != 0xDEADBEEF) )
			$FAIL("one entry \"%s\": new accepted %u", l_one_bad[i], l_nf);
		else	{
			snprintf(l_oldtxt, sizeof(l_oldtxt), "%u%s", old_one_entry(l_one_bad[i]),
				old_one_entry(l_one_bad[i]) ? "" : " = none");
			$INTENDED("one entry", l_one_bad[i], l_oldtxt);
			}
		}
}

/*
**  What the controller goes on with after a line: the queue taken or not, its name, its limit after
**  S_BATCHD$QUE_ADD, and whether it is paused.
*/
typedef struct ql_eff_t {
	int	taken;
	char	name [BATCH$K_QUESZ];
	int	lim;
	int	paused;
} QL$EFF;

static	void	s_ql_old (const char *a_text, QL$EFF *a_eff)
{
char	l_line [BATCH$K_QUESZ + 64];
int	l_lim = 0, l_pau = 0;

	snprintf(l_line, sizeof(l_line), "%s", a_text);
	memset(a_eff, 0, sizeof(*a_eff));
	a_eff->taken	= old_queline(l_line, a_eff->name, sizeof(a_eff->name), &l_lim, &l_pau);
	a_eff->lim	= s_effective_lim(l_lim, BATCH$K_DEFJOBLIM);
	a_eff->paused	= (l_pau != 0);

	if ( !a_eff->taken )
		a_eff->name[0] = '\0';
}

static	int	s_ql_new (const char *a_text, size_t a_len, QL$EFF *a_eff, int *a_what, size_t *a_pos)
{
uint32_t	l_lim = 0xDEADBEEF, l_pau = 0xDEADBEEF;
int		l_sts;

	memset(a_eff, 0, sizeof(*a_eff));
	l_sts = util$scan_queline(a_text, a_len, a_eff->name, sizeof(a_eff->name), &l_lim, &l_pau, a_what, a_pos);
	a_eff->taken	= (a_eff->name[0] != '\0');
	a_eff->lim	= s_effective_lim((l_lim > BATCH$K_MAXJOB) ? 0 : (int) l_lim, BATCH$K_DEFJOBLIM);
	a_eff->paused	= (int) l_pau;

	if ( (l_pau > 1) || (!a_eff->taken && l_pau) )
		{
		$FAIL("queline \"%s\": paused %u for what %d", a_text, l_pau, *a_what);
		a_eff->paused = 0;
		}

	return	l_sts;
}

static	int	s_ql_same (const QL$EFF *a_o, const QL$EFF *a_n)
{
	return	(a_o->taken == a_n->taken) && (!strcmp(a_o->name, a_n->name))
		&& ((!a_o->taken) || ((a_o->lim == a_n->lim) && (a_o->paused == a_n->paused)));
}

static	void	t_queline (void)
{
static const char *l_good [] = {
	"SYS$BATCH 16 0", "slow 1 0", "fast 3 1", "q 512 1", "x 0 0", "SYS$BATCH 16 0\r", "  lead 2 0", "\tlead 2 1",
	"a  2  0", "trail 4 1  ", "trail 4 1\t", "a0123456789012345678901234567890 5 0" + 1,	/* 31 characters */
	"neg 4294967293 0",	/* a -3 that BATCHD's own "!UL" once wrote for a limit ATOI had let through */
	"big 513 0", "zero 0 1", "lead0 0016 0", "two 3 2", "p 1 0001", NULL };
static const char *l_blank [] = { "", " ", "\t", "  \t ", "\r", " \r", NULL };	/* the CR ones: old, a queue named CR */
/* Lines the old code took: junk after the fields - the fields are used, the tail reported */
static const struct { const char *line; const char *name; int lim, paused; } l_tail [] = {
	{ "slow 3 1 junk", "slow", 3, 1 },		/* THE case: a pause followed by junk is still a pause */
	{ "slow 3 1 # paused by the operator", "slow", 3, 1 },
	{ "name 16 0 junk", "name", 16, 0 },
	{ "name 16 0 1", "name", 16, 0 },
	{ "name 16 0\rx", "name", 16, 0 },
	{ "name 16 0\r\r", "name", 16, 0 },
	{ "name 16 00x", "name", 16, 0 },
	{ "name 16 1x", "name", 16, 1 },
	{ NULL, NULL, 0, 0 }
	};
/* Lines of which only the name holds: restored paused, whatever the old code made of them */
static const char *l_name [] = {
	"slow -1 1",			/* old: paused, the default limit - must stay paused */
	"slow +3 1",			/* old: paused */
	"name", "name ", "name 16", "name 16 ", "name x 0", "name 16 x", "name -1 0", "name +1 0", "name 16 -1",
	"name 0x10 0", "name 16,0", "name 4294967296 0", "name 99999999999999999999 1", "name 16 99999999999999999999", NULL };
/* Lines with nothing to use */
static const char *l_none [] = {
	"a0123456789012345678901234567890 5 1",	/* 32 characters: old cut it to a queue of another name */
	NULL };
QL$EFF		l_o, l_n;
char		l_line [BATCH$K_QUESZ + 64], l_oldtxt [80], l_nname [BATCH$K_QUESZ];
uint32_t	l_nlim, l_npau;
size_t		l_pos;
int		l_ns, l_what;

	for ( int i = 0; l_good[i]; i++, s_cases++ )
		{
		s_ql_old(l_good[i], &l_o);
		l_ns = s_ql_new(l_good[i], strlen(l_good[i]), &l_n, &l_what, &l_pos);

		if ( (!$IS_SUCCESS(l_ns)) || (l_what != UTIL$K_QL_WHOLE) || (!l_o.taken) || (!s_ql_same(&l_o, &l_n)) )
			$FAIL("queline \"%s\": old %d \"%s\" %d %d, new %08X/%d \"%s\" %d %d", l_good[i], l_o.taken, l_o.name, l_o.lim, l_o.paused,
				(unsigned) l_ns, l_what, l_n.name, l_n.lim, l_n.paused);
		}

	for ( int i = 0; l_blank[i]; i++, s_cases++ )
		{
		s_ql_old(l_blank[i], &l_o);
		l_ns = s_ql_new(l_blank[i], strlen(l_blank[i]), &l_n, &l_what, &l_pos);

		if ( (!$IS_SUCCESS(l_ns)) || (l_what != UTIL$K_QL_WHOLE) || (l_n.taken) )
			$FAIL("queline blank \"%s\": new %08X/%d \"%s\"", l_blank[i], (unsigned) l_ns, l_what, l_n.name);
		else if ( l_o.taken )
			$INTENDED("queline", "a lone CR", "a queue named CR");
		}

	for ( int i = 0; l_tail[i].name; i++, s_cases++ )
		{
		s_ql_old(l_tail[i].line, &l_o);
		l_ns = s_ql_new(l_tail[i].line, strlen(l_tail[i].line), &l_n, &l_what, &l_pos);

		if ( (l_ns != BATCH$_IVVALUE) || (l_what != UTIL$K_QL_TAIL) || (!s_ql_same(&l_o, &l_n)) || (strcmp(l_n.name, l_tail[i].name))
			|| (l_n.lim != l_tail[i].lim) || (l_n.paused != l_tail[i].paused) || (l_pos == 0) || (l_pos > strlen(l_tail[i].line)) )
			$FAIL("queline tail \"%s\": old %d \"%s\" %d %d, new %08X/%d \"%s\" %d %d at %zu", l_tail[i].line, l_o.taken, l_o.name,
				l_o.lim, l_o.paused, (unsigned) l_ns, l_what, l_n.name, l_n.lim, l_n.paused, l_pos);
		else	printf("  reported: queline    %-28s the fields used, the tail named at column %zu\n", l_tail[i].line, l_pos + 1);
		}

	for ( int i = 0; l_name[i]; i++, s_cases++ )
		{
		s_ql_old(l_name[i], &l_o);
		l_ns = s_ql_new(l_name[i], strlen(l_name[i]), &l_n, &l_what, &l_pos);

		/* The name is the old one, the queue paused (never less paused than before), the default limit */
		if ( (l_ns != BATCH$_IVVALUE) || (l_what != UTIL$K_QL_NAME) || (!l_n.taken) || (strcmp(l_o.name, l_n.name))
			|| (!l_n.paused) || (l_n.lim != BATCH$K_DEFJOBLIM) || (l_pos > strlen(l_name[i])) )
			$FAIL("queline name-only \"%s\": old %d \"%s\" %d %d, new %08X/%d \"%s\" %d %d", l_name[i], l_o.taken, l_o.name, l_o.lim,
				l_o.paused, (unsigned) l_ns, l_what, l_n.name, l_n.lim, l_n.paused);
		else if ( !s_ql_same(&l_o, &l_n) )
			{
			snprintf(l_oldtxt, sizeof(l_oldtxt), "\"%s\" limit %d %s", l_o.name, l_o.lim, l_o.paused ? "paused" : "open");
			printf("  changed:  queline    %-28s old: %s, new: paused, limit %d\n", l_name[i], l_oldtxt, l_n.lim);
			s_intended++;
			}
		}

	for ( int i = 0; l_none[i]; i++, s_cases++ )
		{
		s_ql_old(l_none[i], &l_o);
		l_ns = s_ql_new(l_none[i], strlen(l_none[i]), &l_n, &l_what, &l_pos);

		if ( (l_ns != BATCH$_IVVALUE) || (l_what != UTIL$K_QL_NONE) || (l_n.taken) || (l_n.paused) )
			$FAIL("queline none \"%s\": new %08X/%d \"%s\" %d", l_none[i], (unsigned) l_ns, l_what, l_n.name, l_n.paused);
		else if ( l_o.taken )
			{
			snprintf(l_oldtxt, sizeof(l_oldtxt), "a queue \"%s\"", l_o.name);
			$INTENDED("queline", l_none[i], l_oldtxt);
			}
		}

	/*
	**  The round trip: lines made as S_BATCHD$QUE_SAVE makes them ("!AZ !UL !UL", the LF cut off as
	**  S_BATCHD$QUE_LOAD cuts it) are read back the same by the old code and the new.
	*/
	{
	static const char *l_names [] = { "SYS$BATCH", "slow", "fast", "q", "A_B-C.D", "0123456789012345678901234567890", NULL };
	static const int l_lims [] = { 1, 2, 16, 100, 511, 512 };

	for ( int n = 0; l_names[n]; n++ )
		for ( unsigned k = 0; k < sizeof(l_lims) / sizeof(l_lims[0]); k++ )
			for ( int p = 0; p < 2; p++, s_cases++ )
				{
				util$mkfspec(l_line, sizeof(l_line), "!AZ !UL !UL",
					(const fao_prm_t []) { (fao_prm_t) l_names[n], (fao_prm_t) l_lims[k], (fao_prm_t) p }, 3);

				s_ql_old(l_line, &l_o);
				l_ns = s_ql_new(l_line, strlen(l_line), &l_n, &l_what, &l_pos);

				if ( (!$IS_SUCCESS(l_ns)) || (!s_ql_same(&l_o, &l_n)) || (strcmp(l_n.name, l_names[n])) || (l_n.lim != l_lims[k])
					|| (l_n.paused != p) )
					$FAIL("queline round trip \"%s\": new %08X/%d \"%s\" %d %d", l_line, (unsigned) l_ns, l_what, l_n.name,
						l_n.lim, l_n.paused);
				}
	}

	/*
	**  Tabs between the fields: the controller never writes them. The old code took a tab for a
	**  part of the name, so "a<TAB>2<TAB>0" was a queue of that name; a tab is a blank to the
	**  scanner, and the line is the queue "a" with a limit of 2. Listed as a change, not refused.
	*/
	s_cases++;
	s_ql_old("a\t2\t0", &l_o);
	l_ns = s_ql_new("a\t2\t0", 5, &l_n, &l_what, &l_pos);

	if ( (!$IS_SUCCESS(l_ns)) || (strcmp(l_n.name, "a")) || (l_n.lim != 2) || (l_n.paused) || (!l_o.taken) || (strcmp(l_o.name, "a\t2\t0")) )
		$FAIL("queline with tabs: old %d \"%s\", new %08X \"%s\" %d %d", l_o.taken, l_o.name, (unsigned) l_ns, l_n.name, l_n.lim, l_n.paused);
	else	printf("  changed:  queline    \"a<TAB>2<TAB>0\"             old: a queue of that name, new: queue \"a\", limit 2\n");

	/* A NUL inside the line: the name stops at the NUL, nothing after it is a word end: nothing to use */
	s_cases++;
	l_ns = s_ql_new("ab\0c 1 1", 8, &l_n, &l_what, &l_pos);

	if ( (l_ns != BATCH$_IVVALUE) || (l_what != UTIL$K_QL_NONE) || (l_n.taken) )
		$FAIL("queline with a NUL: new %08X/%d \"%s\"", (unsigned) l_ns, l_what, l_n.name);

	/* The name buffer is never overrun, whatever its size; a name that does not fit is nothing to use */
	for ( size_t l_sz = 1; l_sz <= 8; l_sz++, s_cases++ )
		{
		char	*l_small = malloc(l_sz);

		l_ns = util$scan_queline("abcd 1 1", 8, l_small, l_sz, &l_nlim, &l_npau, &l_what, &l_pos);

		if ( (l_sz <= 4) ? ((l_ns != BATCH$_IVVALUE) || (l_what != UTIL$K_QL_NONE) || (l_small[0]) || (l_npau))
				 : ((!$IS_SUCCESS(l_ns)) || (strcmp(l_small, "abcd")) || (l_npau != 1)) )
			$FAIL("queline into a name buffer of %zu: %08X/%d", l_sz, (unsigned) l_ns, l_what);

		free(l_small);
		}

	(void) l_nname;
}

/*
**  The uid and gid fields of /etc/passwd (UTIL.C S_ETC_NUM, a static routine, is reached through UTIL$GETPW):
**  root is found by number 0 with the uid and gid 0 and by its name, a number that nobody has is not found.
*/
static	void	t_etcnum (void)
{
UTIL$PWENT	l_pw;

	s_cases++;
	if ( (BATCH$_NORMAL != util$getpw(NULL, 0, &l_pw)) || l_pw.pw_uid || l_pw.pw_gid )
		$FAIL("etcnum: the user 0 is not root with uid 0 gid 0");

	s_cases++;
	if ( (BATCH$_NORMAL != util$getpw("root", -1, &l_pw)) || l_pw.pw_uid )
		$FAIL("etcnum: root is not found by name");

	s_cases++;
	if ( BATCH$_NOSUCHUSER != util$getpw(NULL, 2147483646, &l_pw) )
		$FAIL("etcnum: the user 2147483646 is found");
}

int	main (void)
{
	if ( $IS_FAILURE(msg$init()) )
		{
		printf("%%BATCH-F-SCANTEST, msg$init failed\n");
		return	EXIT_FAILURE;
		}

	static const struct { const char *name; void (*fn)(void); } l_t [] = {
		{ "delta time (UTIL$SCAN_DELTA)", t_delta }, { "processor list (UTIL$PARSE_CPULIST)", t_cpulist },
		{ "qualifier numbers (SCAN_NUM0, SCAN_UINT)", t_qualnum }, { "entries (UTIL$SCAN_ENTRY, one entry)", t_entry },
		{ "queues.dat line (UTIL$SCAN_QUELINE)", t_queline }, { "/etc/passwd smoke test (UTIL$GETPW)", t_etcnum } };

	for ( unsigned i = 0; i < sizeof(l_t) / sizeof(l_t[0]); i++ )
		{
		int	l_c = s_cases, l_i = s_intended;

		l_t[i].fn();
		printf("  %-40s %3d cases, %3d intended changes\n", l_t[i].name, s_cases - l_c, s_intended - l_i);
		}

	if ( s_fails )
		{
		printf("%%BATCH-F-SCANTEST, %d of %d cases failed\n", s_fails, s_cases);
		return	EXIT_FAILURE;
		}

	printf("%%BATCH-S-SCANTEST, %d cases, the legitimate ones identical, %d intended changes of what the old code took\n",
		s_cases, s_intended);

	return	EXIT_SUCCESS;
}
