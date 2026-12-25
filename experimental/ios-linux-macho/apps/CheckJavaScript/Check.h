#include <stdio.h>
extern int failures, checks;
#define CHECK(...) ((void)(checks++, (__VA_ARGS__) || (failures++, printf("FAILED %s:%d: %s\n", __FILE_NAME__, __LINE__, #__VA_ARGS__), 0)))
void check_c(void);
