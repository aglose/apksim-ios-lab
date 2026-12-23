#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define APX_QR_MOST 177  // modules along a side of the largest
// Puts the modules, 1 for a dark one, row by row from the top into dark, which has room for the largest. level: 0 to 3
// for L, M, Q and H; mask: 0 to 7, or -1 for the one that is best to read. The side, 0 when the message is too long.
int apx_qr_code(const uint8_t *data, size_t length, int level, int mask, uint8_t *dark);
