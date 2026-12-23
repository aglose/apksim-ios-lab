#ifndef APX_STRING_H
#define APX_STRING_H
#include <sys/cdefs.h>
#include <sys/types.h>
__BEGIN_DECLS
void *memcpy(void *restrict, const void *restrict, size_t), *memmove(void *, const void *, size_t), *memset(void *, int, size_t), *memchr(const void *, int, size_t), *memmem(const void *, size_t, const void *, size_t);
int memcmp(const void *, const void *, size_t), strcmp(const char *, const char *), strncmp(const char *, const char *, size_t), strcasecmp(const char *, const char *), strncasecmp(const char *, const char *, size_t), strcoll(const char *, const char *);
size_t strlen(const char *), strnlen(const char *, size_t), strspn(const char *, const char *), strcspn(const char *, const char *), strlcpy(char *restrict, const char *restrict, size_t), strlcat(char *restrict, const char *restrict, size_t);
char *strcpy(char *restrict, const char *restrict), *strncpy(char *restrict, const char *restrict, size_t), *strcat(char *restrict, const char *restrict), *strncat(char *restrict, const char *restrict, size_t), *strchr(const char *, int), *strrchr(const char *, int), *strstr(const char *, const char *), *strcasestr(const char *, const char *), *strpbrk(const char *, const char *), *strdup(const char *), *strndup(const char *, size_t), *strtok(char *restrict, const char *restrict), *strtok_r(char *restrict, const char *restrict, char **restrict), *strsep(char **, const char *), *strerror(int);
void bzero(void *, size_t);
void memset_pattern4(void *, const void *, size_t), memset_pattern8(void *, const void *, size_t), memset_pattern16(void *, const void *, size_t);
__END_DECLS
#endif
