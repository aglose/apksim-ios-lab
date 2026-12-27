#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
extern _Atomic int checks, failed;
#define CHECK(...) ((void)(checks++, (__VA_ARGS__) || (failed++, printf("FAIL %s line %d: %s\n", __FILE_NAME__, __LINE__, #__VA_ARGS__), 0)))
void wait_for(BOOL (^good)(void));
void check_schemes(void);
