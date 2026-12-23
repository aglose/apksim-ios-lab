// .ipa / .app.zip reading, container export and import, and the few Info.plist strings the host needs.
#ifndef ARCHIVE_H
#define ARCHIVE_H
#include <stdbool.h>
#include <stddef.h>
// Each returns NULL on success or a malloc'd message.
char *apx_unzip(const char *zip, const char *dir);
char *apx_zip_dirs(const char *zip, const char *root, const char *const *names, long *bytes);
char *apx_remove_tree(const char *path);
int apx_mkdirs(const char *path);
// Path of the .app under dir (Payload/X.app, X.app or one folder deeper), malloc'd, or NULL.
char *apx_find_app(const char *dir);
// A top-level string of an XML or binary property list, malloc'd, or NULL.
char *apx_plist_string(const char *path, const char *key);
#endif
