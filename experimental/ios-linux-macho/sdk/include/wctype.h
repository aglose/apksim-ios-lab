#ifndef APX_WCTYPE_H
#define APX_WCTYPE_H
#include <wchar.h>
__BEGIN_DECLS
int iswalpha(wint_t), iswdigit(wint_t), iswalnum(wint_t), iswspace(wint_t), iswupper(wint_t), iswlower(wint_t), iswpunct(wint_t);
wint_t towlower(wint_t), towupper(wint_t);
__END_DECLS
#endif
