/*
**++
**  MODULE:		FAULT.C
**  IDENT:		X.02-03ECO02
**  REV:		02.03.02
**
**  FACILITY:		BATCH
**
**  ABSTRACT:		Fault injection for the functional test, loaded into the job controller by
**			LD_PRELOAD. It stands in front of read(2) and write(2) of the C library and makes
**			them fail on the file of the queue states only, so that smoke.sh can show what a
**			failed read and a failed write leave behind - a failure a real disk gives when it
**			pleases, not when a test asks.
**
**			Environment (nothing set - nothing changed):
**			  BATCH_FAULT_FLAG  - a file; faults are injected only while it exists, so a test
**			                      makes a failure transient by removing it;
**			  BATCH_FAULT_READ  - offset of queues.dat from which read(2) fails with EIO;
**			  BATCH_FAULT_WRITE - offset of a file named queues.* from which write(2) fails
**			                      with ENOSPC; a write across it is cut short there first.
**
**  AUTHOR:		StarLet Squad and Ruslan R. Laishev (AKA: BadAss SysMan)
**
**  CREATION DATE:	29-NOV-2026
**
**  MODIFICATION HISTORY:
**
**	29-NOV-2026	RRL	X.02-03ECO02	Initial revision: the saves of queues.dat (TheWorks todo of
**				29-NOV-2026) are checked against a failed read and a failed write.
**--
*/

#ifndef	_GNU_SOURCE
#define	_GNU_SOURCE	1
#endif

#include	<dlfcn.h>
#include	<errno.h>
#include	<stdio.h>
#include	<stdlib.h>
#include	<string.h>
#include	<unistd.h>
#include	<sys/types.h>

#define	__MODULE__	"FAULT"
#define	__IDENT__	"X.02-03ECO02"
#define	__REV__		"02.03.02"

typedef	ssize_t	(*FAULT$READ) (int, void *, size_t);
typedef	ssize_t	(*FAULT$WRITE) (int, const void *, size_t);

/*
**  The base name of the file a descriptor is open on, from /proc; an empty string where it is not a
**  file or the link cannot be read.
*/
static	void	s_fault$name (
			int	a_fd,
			char *	a_name,
			size_t	a_size
			)
{
char	l_lnk [64], l_path [4096], *l_p;
ssize_t	l_len;

	a_name[0] = '\0';

	snprintf(l_lnk, sizeof(l_lnk), "/proc/self/fd/%d", a_fd);

	if ( 0 >= (l_len = readlink(l_lnk, l_path, sizeof(l_path) - 1)) )
		return;

	l_path[l_len] = '\0';
	l_p = strrchr(l_path, '/');
	l_p = (l_p) ? l_p + 1 : l_path;

	if ( (l_len = (ssize_t) strlen(l_p)) < (ssize_t) a_size )
		memcpy(a_name, l_p, (size_t) l_len + 1);
}

/*
**  Whether a fault is armed by the variable named, and from which offset.
*/
static	int	s_fault$armed (
			const char *	a_var,
			off_t *		a_from
			)
{
const char *	l_flag, *l_val;

	if ( !(l_val = getenv(a_var)) )
		return	0;

	if ( (l_flag = getenv("BATCH_FAULT_FLAG")) && (access(l_flag, F_OK)) )
		return	0;

	*a_from = (off_t) strtoll(l_val, NULL, 10);

	return	1;
}

ssize_t	read (
		int	a_fd,
		void *	a_buf,
		size_t	a_len
		)
{
static	FAULT$READ	s_read;
char	l_name [256];
off_t	l_from, l_pos;

	if ( !s_read )
		s_read = (FAULT$READ) dlsym(RTLD_NEXT, "read");

	if ( s_fault$armed("BATCH_FAULT_READ", &l_from) )
		{
		s_fault$name(a_fd, l_name, sizeof(l_name));

		if ( (!strcmp(l_name, "queues.dat")) && (0 <= (l_pos = lseek(a_fd, 0, SEEK_CUR))) && (l_pos >= l_from) )
			{
			errno = EIO;

			return	-1;
			}
		}

	return	s_read(a_fd, a_buf, a_len);
}

ssize_t	write (
		int		a_fd,
		const void *	a_buf,
		size_t		a_len
		)
{
static	FAULT$WRITE	s_write;
char	l_name [256];
off_t	l_from, l_pos;

	if ( !s_write )
		s_write = (FAULT$WRITE) dlsym(RTLD_NEXT, "write");

	if ( s_fault$armed("BATCH_FAULT_WRITE", &l_from) )
		{
		s_fault$name(a_fd, l_name, sizeof(l_name));

		if ( (!strncmp(l_name, "queues.", 7)) && (0 <= (l_pos = lseek(a_fd, 0, SEEK_CUR))) )
			{
			if ( l_pos >= l_from )
				{
				errno = ENOSPC;

				return	-1;
				}

			/* A write across the offset is cut short, as a disk filling up does */
			if ( l_pos + (off_t) a_len > l_from )
				a_len = (size_t) (l_from - l_pos);
			}
		}

	return	s_write(a_fd, a_buf, a_len);
}
