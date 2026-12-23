#ifndef APX_COPYFILE_H
#define APX_COPYFILE_H
#include <sys/cdefs.h>
#include <sys/types.h>
typedef struct _copyfile_state *copyfile_state_t;
typedef uint32_t copyfile_flags_t;
#define COPYFILE_ACL (1 << 0)
#define COPYFILE_STAT (1 << 1)
#define COPYFILE_XATTR (1 << 2)
#define COPYFILE_DATA (1 << 3)
#define COPYFILE_METADATA 7
#define COPYFILE_ALL 15
#define COPYFILE_EXCL (1 << 17)
#define COPYFILE_UNLINK (1 << 21)
__BEGIN_DECLS
copyfile_state_t copyfile_state_alloc(void);
int copyfile_state_free(copyfile_state_t);
int copyfile(const char *from, const char *to, copyfile_state_t, copyfile_flags_t), fcopyfile(int from, int to, copyfile_state_t, copyfile_flags_t);
__END_DECLS
#endif
