// Stand-ins for the most used SF Symbols: own simple line drawings, by the symbol's name.
//
// A drawing is a string of moves on a grid 24 high: M L C Q Z as in SVG, O x y r a circle, R x y w h r a rounded
// rectangle, A x y r a0 a1 an arc in degrees (clockwise on the screen); s strokes what was drawn, f fills it, e fills
// even-odd, k erases its line and x its inside, T c a character of the system font in the middle. Names are put
// together as in SF Symbols: BASE[.circle|.square][.fill], BASE.slash, and any of these with .badge (a dot at the top) or
// .badge.OTHER (a disc with the other symbol at the bottom), before or after the .fill.
#import "UIImage_Private.h"
#import "UIFont_Private.h"
#import "CoreGraphics/CGPrivate.h"
#include "apx.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { const char *name; int width; const char *line, *fill; } Symbol;  // fill NULL: only a line drawing

#define BUBBLE                                                                                                         \
  "M 12 4 C 6.5 4 2.5 7 2.5 11.5 C 2.5 14 3.8 16 6 17.3 L 5.2 21 L 9.5 18.7 C 10.3 18.9 11.1 19 12 19 C 17.5 19 21.5 " \
  "16 21.5 11.5 C 21.5 7 17.5 4 12 4 Z"
#define HEART                                                                                                         \
  "M 12 20.5 C 5 15.5 2.5 12 2.5 8.5 C 2.5 5.5 4.8 3.5 7.3 3.5 C 9.3 3.5 11 4.6 12 6.3 C 13 4.6 14.7 3.5 16.7 3.5 C " \
  "19.2 3.5 21.5 5.5 21.5 8.5 C 21.5 12 19 15.5 12 20.5 Z"
#define STAR "M 12 2.5 L 14.8 8.9 L 21.7 9.5 L 16.5 14.1 L 18 20.9 L 12 17.3 L 6 20.9 L 7.5 14.1 L 2.3 9.5 L 9.2 8.9 Z"
#define BELL "M 4 17 C 6 15.5 6 13 6 10 C 6 6 8.5 3.8 12 3.8 C 15.5 3.8 18 6 18 10 C 18 13 18 15.5 20 17 Z"
#define BOOKMARK "M 6 3 L 18 3 L 18 21 L 12 16 L 6 21 Z"
#define DOC "M 6 2.5 L 14 2.5 L 19 7.5 L 19 21.5 L 5 21.5 L 5 3.5 L 6 2.5 Z"
#define FOLDER "M 2.5 6 L 9 6 L 11 8 L 21.5 8 L 21.5 19 L 2.5 19 Z"
#define TAG "M 3 3 L 12 3 L 21 12 L 12 21 L 3 12 Z"
#define TRASH "M 5.5 6.5 L 18.5 6.5 L 17.5 21.5 L 6.5 21.5 Z"
#define HOUSE "M 5 10.5 L 12 4.5 L 19 10.5 L 19 20.5 L 14.5 20.5 L 14.5 14.5 L 9.5 14.5 L 9.5 20.5 L 5 20.5 Z"
#define BODY "M 4 20.5 C 4 16 7 14 12 14 C 17 14 20 16 20 20.5 Z"
#define CAMERA "M 2.5 7 L 7 7 L 8.8 4.5 L 15.2 4.5 L 17 7 L 21.5 7 L 21.5 19.5 L 2.5 19.5 Z"
#define BOLT "M 13.5 2 L 5 13.5 L 11 13.5 L 9.5 22 L 19 9.8 L 12.8 9.8 Z"
#define MOON \
  "M 20 14.5 C 14 17 7.5 12 9.5 3.5 C 5 5 2.8 9 3.5 13 C 4.5 18.5 10 22 15 20.3 C 17.5 19.4 19.2 17.3 20 14.5 Z"
#define CLOUD                                                                                                        \
  "M 7 18.5 C 4 18.5 2 16.7 2 14.2 C 2 12 3.6 10.4 5.8 10.2 C 6.4 7.2 8.8 5.2 11.8 5.2 C 15 5.2 17.4 7.2 18 10.2 C " \
  "20.4 10.4 22 12 22 14.3 C 22 16.7 20.1 18.5 17.4 18.5 Z"
#define CLOUD_UP                                                                                                      \
  "M 7 15.5 C 4 15.5 2 13.7 2 11.2 C 2 9 3.6 7.4 5.8 7.2 C 6.4 4.2 8.8 2.2 11.8 2.2 C 15 2.2 17.4 4.2 18 7.2 C 20.4 " \
  "7.4 22 9 22 11.3 C 22 13.7 20.1 15.5 17.4 15.5 Z"
#define FLAME                                                                                                          \
  "M 12.5 2 C 13 6 18.5 8.5 18.5 14.5 C 18.5 19 15.5 21.8 12 21.8 C 8.3 21.8 5.5 19 5.5 15 C 5.5 12 7 10 8 8.5 C 8.6 " \
  "10 9.2 11 10.2 11.5 C 10 8 10.5 4.5 12.5 2 Z"
#define PHONE                                                                                                          \
  "M 6.5 3 L 9.5 7.8 L 7.6 10 C 9 13 11 15 14 16.4 L 16.2 14.5 L 21 17.5 C 20.5 20 18.8 21 16.8 21 C 9.5 21 3 14.5 3 " \
  "7.2 C 3 5.2 4 3.5 6.5 3 Z"
#define SPEAKER "M 3 9 L 7 9 L 12.5 4.5 L 12.5 19.5 L 7 15 L 3 15 Z"
#define PLAY "M 6 3.5 L 20.5 12 L 6 20.5 Z"
#define THUMB                                                                                                        \
  "M 8 11 L 12 3 C 14 3 14.8 4.3 14.4 6.2 L 13.6 9.5 L 19 9.5 C 20.8 9.5 21.3 11 20.8 12.5 L 18.8 18.5 C 18.4 19.8 " \
  "17.6 20.5 16.2 20.5 L 8 20.5 Z M 3 11 L 5.5 11 L 5.5 20.5 L 3 20.5 Z"
#define CART "M 1.5 4 L 5 4 L 7.5 15.5 L 19 15.5 L 21.5 7 L 5.7 7"
#define PIN "M 12 22 C 8 16.5 5 13.5 5 9.5 C 5 5.5 8 2.5 12 2.5 C 16 2.5 19 5.5 19 9.5 C 19 13.5 16 16.5 12 22 Z"
#define ARROWHEAD "M 21 3 L 3 10.8 L 11.2 12.8 L 13.2 21 Z"
#define TRIANGLE "M 12 3 L 22 20.5 L 2 20.5 Z"
#define UP_ARROW "M 12 15 L 12 3 M 8 6.8 L 12 2.8 L 16 6.8 s "
#define FLAG "M 5 4 C 9 2 12 6 19 4 L 19 14 C 12 16 9 12 5 14 Z"
#define KEY "O 8 8 5 M 11.7 11.7 L 20 20 M 16.5 16.5 L 19 14"
#define EYE "M 1.5 12 C 6 5 18 5 22.5 12 C 18 19 6 19 1.5 12 Z"
#define SHARE_BOX "M 8.5 9 L 5 9 L 5 21 L 19 21 L 19 9 L 15.5 9 s "
#define BOOK                                                                                                           \
  "M 14 6 C 11 3.6 6.5 3.4 2.5 5 L 2.5 19.5 C 6.5 18 11 18.2 14 20.5 C 17 18.2 21.5 18 25.5 19.5 L 25.5 5 C 21.5 3.4 " \
  "17 3.6 14 6 Z"
#define DROP \
  "M 10 2.5 C 13 7 16.5 10.8 16.5 15 C 16.5 19 13.6 21.5 10 21.5 C 6.4 21.5 3.5 19 3.5 15 C 3.5 10.8 7 7 10 2.5 Z"
#define SHIELD                                                                                                       \
  "M 11 2.5 C 13.5 4.3 16 5 19 5 L 19 12 C 19 16.8 15.8 19.8 11 21.8 C 6.2 19.8 3 16.8 3 12 L 3 5 C 6 5 8.5 4.3 11 " \
  "2.5 Z"
#define DELETE \
  "M 9.5 4.5 L 23 4.5 C 24.6 4.5 25.5 5.4 25.5 7 L 25.5 17 C 25.5 18.6 24.6 19.5 23 19.5 L 9.5 19.5 L 2.5 12 Z"
#define BULB \
  "M 7.5 16 C 7.5 13.5 4 12.5 4 8.3 C 4 5 6.6 2.5 10 2.5 C 13.4 2.5 16 5 16 8.3 C 16 12.5 12.5 13.5 12.5 16 Z"
#define THUMB_DOWN                                                                                                     \
  "M 16 13 L 12 21 C 10 21 9.2 19.7 9.6 17.8 L 10.4 14.5 L 5 14.5 C 3.2 14.5 2.7 13 3.2 11.5 L 5.2 5.5 C 5.6 4.2 6.4 " \
  "3.5 7.8 3.5 L 16 3.5 Z M 21 13 L 18.5 13 L 18.5 3.5 L 21 3.5 Z"

static const Symbol symbols[] = {
    {"plus", 22, "M 11 3.5 L 11 20.5 M 2.5 12 L 19.5 12 s", 0},
    {"minus", 22, "M 2.5 12 L 19.5 12 s", 0},
    {"multiply", 22, "M 4.5 5.5 L 17.5 18.5 M 17.5 5.5 L 4.5 18.5 s", 0},
    {"xmark", 22, "M 4.5 5.5 L 17.5 18.5 M 17.5 5.5 L 4.5 18.5 s", 0},
    {"checkmark", 22, "M 3.5 13 L 8.8 19 L 18.5 4.8 s", 0},
    {"chevron.left", 14, "M 10.5 4 L 3 12 L 10.5 20 s", 0},
    {"chevron.backward", 14, "M 10.5 4 L 3 12 L 10.5 20 s", 0},
    {"chevron.right", 14, "M 3.5 4 L 11 12 L 3.5 20 s", 0},
    {"chevron.forward", 14, "M 3.5 4 L 11 12 L 3.5 20 s", 0},
    {"chevron.up", 24, "M 4 15.5 L 12 8 L 20 15.5 s", 0},
    {"chevron.down", 24, "M 4 8.5 L 12 16 L 20 8.5 s", 0},
    {"chevron.up.chevron.down", 18, "M 4 9 L 9 4 L 14 9 M 4 15 L 9 20 L 14 15 s", 0},
    {"arrow.left", 24, "M 21 12 L 3.5 12 M 10 5 L 3 12 L 10 19 s", 0},
    {"arrow.backward", 24, "M 21 12 L 3.5 12 M 10 5 L 3 12 L 10 19 s", 0},
    {"arrow.right", 24, "M 3 12 L 20.5 12 M 14 5 L 21 12 L 14 19 s", 0},
    {"arrow.forward", 24, "M 3 12 L 20.5 12 M 14 5 L 21 12 L 14 19 s", 0},
    {"arrow.up", 22, "M 11 21 L 11 3.5 M 4 10 L 11 3 L 18 10 s", 0},
    {"arrow.down", 22, "M 11 3 L 11 20.5 M 4 14 L 11 21 L 18 14 s", 0},
    {"arrow.up.right", 22, "M 4.5 18.5 L 17 6 M 7 5.5 L 17.5 5.5 L 17.5 16 s", 0},
    {"arrow.clockwise", 24, "A 12 12.5 8 -40 260 s M 19.5 2.8 L 19.3 8.6 L 13.8 7.6 Z f", 0},
    {"arrow.counterclockwise", 24, "A 12 12.5 8 280 580 s M 4.5 2.8 L 4.7 8.6 L 10.2 7.6 Z f", 0},
    {"arrow.triangle.2.circlepath", 26,
     "A 13 12 8 200 340 s A 13 12 8 20 160 s M 23.5 5.5 L 22 11 L 17.5 8 Z f M 2.5 18.5 L 4 13 L 8.5 16 Z f", 0},
    {"arrow.uturn.backward", 24, "M 8 3.5 L 3.5 8 L 8 12.5 M 4 8 L 15 8 C 22.5 8 22.5 19.5 15 19.5 L 10 19.5 s", 0},
    {"arrow.uturn.left", 24, "M 8 3.5 L 3.5 8 L 8 12.5 M 4 8 L 15 8 C 22.5 8 22.5 19.5 15 19.5 L 10 19.5 s", 0},
    {"magnifyingglass", 24, "O 10 10 7 s M 15.2 15.2 L 21 21 s", 0},
    {"line.horizontal.3", 24, "M 3 6 L 21 6 M 3 12 L 21 12 M 3 18 L 21 18 s", 0},
    {"line.3.horizontal", 24, "M 3 6 L 21 6 M 3 12 L 21 12 M 3 18 L 21 18 s", 0},
    {"line.3.horizontal.decrease", 24, "M 3 6 L 21 6 M 6 12 L 18 12 M 9.5 18 L 14.5 18 s", 0},
    {"list.bullet", 26,
     "M 8.5 6 L 23.5 6 M 8.5 12 L 23.5 12 M 8.5 18 L 23.5 18 s O 3.6 6 1.4 f O 3.6 12 1.4 f O 3.6 18 1.4 f", 0},
    {"checklist", 26,
     "M 11 6 L 23.5 6 M 11 12 L 23.5 12 M 11 18 L 23.5 18 M 2.5 6 L 4.3 8 L 7.5 4 M 2.5 12 L 4.3 14 L 7.5 10 s O 5 18 1.6 s", 0},
    {"list.dash", 26,
     "M 8.5 6 L 23.5 6 M 8.5 12 L 23.5 12 M 8.5 18 L 23.5 18 M 2.5 6 L 4 6 M 2.5 12 L 4 12 M 2.5 18 L 4 18 s", 0},
    {"ellipsis", 24, "O 5 12 1.9 f O 12 12 1.9 f O 19 12 1.9 f", 0},
    {"slider.horizontal.3", 26,
     "M 2.5 6 L 14 6 M 19 6 L 23.5 6 M 2.5 12 L 6 12 M 11 12 L 23.5 12 M 2.5 18 L 14 18 M 19 18 L 23.5 18 s O 16.5 6 "
     "2.4 s O 8.5 12 2.4 s O 16.5 18 2.4 s",
     0},
    {"square.grid.2x2", 24,
     "R 3 3 7.5 7.5 1.5 s R 13.5 3 7.5 7.5 1.5 s R 3 13.5 7.5 7.5 1.5 s R 13.5 13.5 7.5 7.5 1.5 s",
     "R 2.2 2.2 9 9 2 f R 12.8 2.2 9 9 2 f R 2.2 12.8 9 9 2 f R 12.8 12.8 9 9 2 f"},
    {"gear", 26, "G 13 12 s O 13 12 3.4 s", "G 13 12 f O 13 12 3.4 x"},
    {"gearshape", 26, "G 13 12 s O 13 12 3.4 s", "G 13 12 f O 13 12 3.4 x"},
    {"house", 26,
     "M 2.5 12 L 13 3 L 23.5 12 M 5.5 10 L 5.5 20.8 L 20.5 20.8 L 20.5 10 M 10.5 20.8 L 10.5 14.5 L 15.5 14.5 L 15.5 "
     "20.8 s",
     "M 13 2.8 L 24 12.4 L 21 12.4 L 21 21.5 L 15.8 21.5 L 15.8 14.5 L 10.2 14.5 L 10.2 21.5 L 5 21.5 L 5 12.4 L 2 "
     "12.4 Z f"},
    {"person", 24, "O 12 7.5 4.3 s " BODY " s", "O 12 7.3 4.9 f " BODY " f"},
    {"cloud.rain", 24, CLOUD_UP " s M 8 18 L 6.8 21.5 M 12.5 18 L 11.3 21.5 M 17 18 L 15.8 21.5 s",
     CLOUD_UP " f " CLOUD_UP " s M 8 18 L 6.8 21.5 M 12.5 18 L 11.3 21.5 M 17 18 L 15.8 21.5 s"},
    {"cloud.heavyrain", 24, CLOUD_UP " s M 7.5 18 L 5.5 23 M 12 18 L 10 23 M 16.5 18 L 14.5 23 s",
     CLOUD_UP " f " CLOUD_UP " s M 7.5 18 L 5.5 23 M 12 18 L 10 23 M 16.5 18 L 14.5 23 s"},
    {"cloud.snow", 24, CLOUD_UP " s O 7 19 1.1 f O 12 19 1.1 f O 17 19 1.1 f O 9.5 22 1.1 f O 14.5 22 1.1 f",
     CLOUD_UP " f " CLOUD_UP " s O 7 19 1.1 f O 12 19 1.1 f O 17 19 1.1 f O 9.5 22 1.1 f O 14.5 22 1.1 f"},
    {"cloud.fog", 24, CLOUD_UP " s M 4.5 18.5 L 19.5 18.5 M 7 22 L 17 22 s",
     CLOUD_UP " f " CLOUD_UP " s M 4.5 18.5 L 19.5 18.5 M 7 22 L 17 22 s"},
    {"cloud.bolt", 24, CLOUD_UP " s M 13.5 15 L 9.5 19 L 13.5 19 L 10.5 23 s",
     CLOUD_UP " f " CLOUD_UP " s M 13.5 17.6 L 9.5 20 L 13.5 20 L 10.5 23.5 s"},
    {"cloud.sun", 28,
     "A 19 8.5 4 -140 60 s M 19 1.2 L 19 2 M 24.2 3.3 L 23.6 3.9 M 26.3 8.5 L 25.5 8.5 M 13.8 3.3 L 14.4 3.9 s M 7 20 "
     "C 4 20 2 18.2 2 15.7 C 2 13.5 3.6 11.9 5.8 11.7 C 6.4 8.7 8.8 6.7 11.8 6.7 C 15 6.7 17.4 8.7 18 11.7 C 20.4 11.9 "
     "22 13.5 22 15.8 C 22 18.2 20.1 20 17.4 20 Z s",
     "O 19 8.5 4.6 f M 19 1.2 L 19 2 M 24.2 3.3 L 23.6 3.9 M 26.3 8.5 L 25.5 8.5 M 13.8 3.3 L 14.4 3.9 s M 7 20 C 4 20 "
     "2 18.2 2 15.7 C 2 13.5 3.6 11.9 5.8 11.7 C 6.4 8.7 8.8 6.7 11.8 6.7 C 15 6.7 17.4 8.7 18 11.7 C 20.4 11.9 22 "
     "13.5 22 15.8 C 22 18.2 20.1 20 17.4 20 Z k M 7 20 C 4 20 2 18.2 2 15.7 C 2 13.5 3.6 11.9 5.8 11.7 C 6.4 8.7 8.8 "
     "6.7 11.8 6.7 C 15 6.7 17.4 8.7 18 11.7 C 20.4 11.9 22 13.5 22 15.8 C 22 18.2 20.1 20 17.4 20 Z f"},
    {"snowflake", 24,
     "M 12 2.5 L 12 21.5 M 3.8 7.2 L 20.2 16.8 M 20.2 7.2 L 3.8 16.8 M 9 4 L 12 6.5 L 15 4 M 9 20 L 12 17.5 L 15 20 M "
     "3.2 10.5 L 7 9 L 6.3 5 M 20.8 13.5 L 17 15 L 17.7 19 M 20.8 10.5 L 17 9 L 17.7 5 M 3.2 13.5 L 7 15 L 6.3 19 s",
     0},
    {"wind", 26,
     "M 2.5 9.5 L 14 9.5 C 18.5 9.5 18 3.5 14.2 4 C 12.6 4.2 12 5.4 12.2 6.5 M 2.5 13 L 20 13 C 25 13 24.5 6.8 20.8 "
     "7.2 C 19.4 7.4 18.7 8.4 18.8 9.4 M 2.5 16.5 L 13 16.5 C 17 16.5 16.5 21.5 13 21 C 11.8 20.8 11.3 20 11.4 19 s",
     0},
    {"thermometer", 16,
     "M 5.2 14.5 L 5.2 5 C 5.2 1.6 10.8 1.6 10.8 5 L 10.8 14.5 C 15 18 12 22 8 22 C 4 22 1 18 5.2 14.5 Z s M 8 8 L 8 "
     "17 s O 8 17.8 2 f",
     0},
    {"umbrella", 26, "M 2.5 12.5 C 3 1.5 23 1.5 23.5 12.5 Z M 13 2.5 L 13 4 M 13 12.5 L 13 19 C 13 22 9 22 9 19 s",
     "M 2.5 12.8 C 3 1.5 23 1.5 23.5 12.8 Z f M 13 2.5 L 13 4 M 13 12.5 L 13 19 C 13 22 9 22 9 19 s"},
    {"sunrise", 26,
     "M 2.5 18.5 L 23.5 18.5 M 6.5 21.8 L 19.5 21.8 s A 13 18 5.2 180 360 s M 13 9 L 13 2.5 M 10 5.2 L 13 2.3 L 16 5.2 "
     "M 4.8 9.8 L 6.2 11.2 M 21.2 9.8 L 19.8 11.2 s",
     0},
    {"sunset", 26,
     "M 2.5 18.5 L 23.5 18.5 M 6.5 21.8 L 19.5 21.8 s A 13 18 5.2 180 360 s M 13 2.5 L 13 9 M 10 6.3 L 13 9.2 L 16 6.3 "
     "M 4.8 9.8 L 6.2 11.2 M 21.2 9.8 L 19.8 11.2 s",
     0},
    {"leaf", 24,
     "M 21.5 3.5 C 22.5 14 18 19.5 11 19.5 C 6.5 19.5 4 17 4 13.5 C 4 6.5 13 8.5 21.5 3.5 Z M 2.5 21.5 C 5 16 10 13.5 "
     "16 11.5 s",
     "M 21.5 3 C 23 14 18 20 11 20 C 6 20 3.5 17 3.5 13.5 C 3.5 6 13 8.5 21.5 3 Z f M 3.5 20.5 C 6 16 10 13.5 16 11.5 "
     "k M 2.5 21.8 L 4.2 19 s"},
    {"dial.min", 24,
     "O 12 13 6.5 s M 12 13 L 8.8 16.2 s O 3.5 18.5 1 f O 2.2 11.5 1 f O 5.5 5.5 1 f O 12 3 1 f O 18.5 5.5 1 f O 21.8 "
     "11.5 1 f O 20.5 18.5 1 f",
     "O 12 13 7.4 f M 12 13 L 8.8 16.2 k O 3.5 18.5 1 f O 2.2 11.5 1 f O 5.5 5.5 1 f O 12 3 1 f O 18.5 5.5 1 f O 21.8 "
     "11.5 1 f O 20.5 18.5 1 f"},
    {"gauge", 24,
     "O 12 12 9.3 s M 12.5 13.5 L 16.5 7.8 s O 12 14 1.8 f O 6.2 13 1 f O 8 8.3 1 f O 12 6.4 1 f O 17.8 13 1 f", 0},
    {"speedometer", 24,
     "O 12 12 9.3 s M 12.5 13.5 L 16.5 7.8 s O 12 14 1.8 f O 6.2 13 1 f O 8 8.3 1 f O 12 6.4 1 f O 17.8 13 1 f", 0},
    {"plus.square.on.square", 24,
     "R 8 8 13.5 13.5 2.5 s M 5 16 C 3.5 16 2.5 15 2.5 13.5 L 2.5 5 C 2.5 3.5 3.5 2.5 5 2.5 L 13.5 2.5 C 15 2.5 16 3.5 "
     "16 5 s M 14.75 11.2 L 14.75 18.3 M 11.2 14.75 L 18.3 14.75 s",
     "M 5 16 C 3.5 16 2.5 15 2.5 13.5 L 2.5 5 C 2.5 3.5 3.5 2.5 5 2.5 L 13.5 2.5 C 15 2.5 16 3.5 16 5 s R 7.3 7.3 14.9 "
     "14.9 2.8 f M 14.75 11.2 L 14.75 18.3 M 11.2 14.75 L 18.3 14.75 k"},
    {"rotate.right", 24, "R 3 10.5 12 11 2 s M 8 6 L 13 6 C 18 6 20 9 20 13.5 M 16.5 10.8 L 20 14.5 L 23 10.8 s",
     "R 2.3 9.8 13.4 12.4 2.2 f M 8 6 L 13 6 C 18 6 20 9 20 13.5 M 16.5 10.8 L 20 14.5 L 23 10.8 s"},
    {"rotate.left", 24, "R 9 10.5 12 11 2 s M 16 6 L 11 6 C 6 6 4 9 4 13.5 M 7.5 10.8 L 4 14.5 L 1 10.8 s",
     "R 8.3 9.8 13.4 12.4 2.2 f M 16 6 L 11 6 C 6 6 4 9 4 13.5 M 7.5 10.8 L 4 14.5 L 1 10.8 s"},
    {"bubble.left.and.bubble.right", 32,
     "M 7.5 14.8 L 4.8 17 L 5.2 13.6 C 3.4 12.4 2.5 10.8 2.5 9 C 2.5 5.5 6 3 10.5 3 C 14.5 3 17.6 4.9 18.4 7.8 s M 20 "
     "8.5 C 25.2 8.5 29.2 11.2 29.2 14.8 C 29.2 16.8 28 18.5 26.2 19.6 L 26.8 22.5 L 23.5 20.8 C 22.4 21 21.2 21.1 20 "
     "21.1 C 14.8 21.1 10.8 18.4 10.8 14.8 C 10.8 11.2 14.8 8.5 20 8.5 Z s",
     "M 9 15.8 L 4.5 18 L 5 14.2 C 3 13 2 11.2 2 9 C 2 5 6 2.4 10.8 2.4 C 15 2.4 18 4 19.2 6.7 C 13.5 7 9 10.5 9 15 Z "
     "f M 20 8.2 C 25.5 8.2 29.7 11 29.7 14.8 C 29.7 16.9 28.5 18.8 26.7 19.9 L 27.3 23.2 L 23.7 21.3 C 22.5 21.5 21.2 "
     "21.6 20 21.6 C 14.5 21.6 10.4 18.8 10.4 14.8 C 10.4 11 14.5 8.2 20 8.2 Z f"},
    {"chart.pie", 24,
     "A 11.5 12.5 8.8 0 270 s M 11.5 3.7 L 11.5 12.5 L 20.3 12.5 M 14.5 2.5 C 18.5 3 21 5.5 21.5 9.5 L 14.5 9.5 Z s",
     "M 11 13 L 20.8 13 C 20.5 18.2 16.5 22 11.2 22 C 5.8 22 1.8 18 1.8 12.8 C 1.8 7.5 5.8 3.5 11 3.2 Z f M 13.5 2 C "
     "18.5 2.3 21.8 5.5 22 10.5 L 13.5 10.5 Z f"},
    {"chart.line.uptrend.xyaxis", 26,
     "M 3 3.5 L 3 20.5 L 23.5 20.5 M 6.5 15.5 L 11 10.5 L 15 13.5 L 21.5 6 M 17.5 5.5 L 22 5.5 L 22 10 s", 0},
    {"percent", 24, "T %", 0},
    {"number", 24, "T #", 0},
    {"at", 24, "T @", 0},
    {"dollarsign", 24, "T $", 0},
    {"textformat", 26, "T Aa", 0},
    {"shuffle", 26,
     "M 2.5 7 L 6 7 C 12 7 13 17 19 17 L 23 17 M 2.5 17 L 6 17 C 8.5 17 10 15.3 11.3 13.4 M 13.5 10.5 C 14.8 8.6 16.5 "
     "7 19 7 L 23 7 M 20 3.8 L 23.3 7 L 20 10.2 M 20 13.8 L 23.3 17 L 20 20.2 s",
     0},
    {"repeat", 26,
     "M 3 11.5 L 3 10 C 3 7.5 4.5 6 7 6 L 22.5 6 M 19 2.5 L 22.8 6 L 19 9.5 M 23 12.5 L 23 14 C 23 16.5 21.5 18 19 18 "
     "L 3.5 18 M 7 14.5 L 3.2 18 L 7 21.5 s",
     0},
    {"forward.end", 24, "M 4 4.5 L 16.5 12 L 4 19.5 Z M 19.5 4.5 L 19.5 19.5 s",
     "M 4 4 L 17 12 L 4 20 Z f M 4 4 L 17 12 L 4 20 Z M 19.8 4.5 L 19.8 19.5 s"},
    {"backward.end", 24, "M 20 4.5 L 7.5 12 L 20 19.5 Z M 4.5 4.5 L 4.5 19.5 s",
     "M 20 4 L 7 12 L 20 20 Z f M 20 4 L 7 12 L 20 20 Z M 4.2 4.5 L 4.2 19.5 s"},
    {"power", 24, "A 12 13 8.3 -58 238 s M 12 2.5 L 12 12 s", 0},
    {"printer", 26,
     "M 7 8 L 7 3 L 19 3 L 19 8 M 6.5 17.5 L 4.5 17.5 C 3 17.5 2.5 16.8 2.5 15.5 L 2.5 10 C 2.5 8.7 3 8 4.5 8 L 21.5 8 "
     "C 23 8 23.5 8.7 23.5 10 L 23.5 15.5 C 23.5 16.8 23 17.5 21.5 17.5 L 19.5 17.5 s R 7 13.5 12 8 1 s",
     "M 7 6.5 L 7 2.8 L 19 2.8 L 19 6.5 Z f R 2 8 22 10 2.5 f R 7 13.5 12 8.3 1 k R 7.8 14.3 10.4 6.7 .5 f"},
    {"archivebox", 26,
     "R 2.5 3.5 21 5 1.2 s M 4.5 8.5 L 4.5 18 C 4.5 20 5.3 20.8 7 20.8 L 19 20.8 C 20.7 20.8 21.5 20 21.5 18 L 21.5 "
     "8.5 M 10 12.5 L 16 12.5 s",
     "R 2 3 22 5 1.2 f M 4 9.5 L 22 9.5 L 22 18.5 C 22 20.8 21 21.5 19 21.5 L 7 21.5 C 5 21.5 4 20.8 4 18.5 Z f M 10 "
     "13 L 16 13 k"},
    {"pin", 18,
     "M 5 2.8 L 13 2.8 M 6 3 L 6 10 C 4 11 3 12.5 3 14.8 L 15 14.8 C 15 12.5 14 11 12 10 L 12 3 M 9 15 L 9 22 s",
     "M 4.5 2 L 13.5 2 L 12.6 9.6 C 14.8 11 15.6 12.5 15.6 15.3 L 2.4 15.3 C 2.4 12.5 3.2 11 5.4 9.6 Z f M 9 15 L 9 22 "
     "s"},
    {"gamecontroller", 30,
     "M 9 6 L 21 6 C 26 6 28 12.5 28 17 C 28 20.5 24.5 20.5 22.5 18 L 20.5 15.5 L 9.5 15.5 L 7.5 18 C 5.5 20.5 2 20.5 "
     "2 17 C 2 12.5 4 6 9 6 Z M 10 8.5 L 10 13 M 7.7 10.7 L 12.3 10.7 s O 19 12.3 1.2 f O 22 9.3 1.2 f",
     "M 9 5.4 L 21 5.4 C 26.5 5.4 28.6 12.5 28.6 17 C 28.6 21.3 24.5 21.3 22 18.4 L 20.2 16.1 L 9.8 16.1 L 8 18.4 C "
     "5.5 21.3 1.4 21.3 1.4 17 C 1.4 12.5 3.5 5.4 9 5.4 Z f M 10 8.5 L 10 13 M 7.7 10.7 L 12.3 10.7 k O 19 12.3 1.3 x "
     "O 22 9.3 1.3 x"},
    {"car", 28,
     "M 3 19 L 3 13 L 5 10.5 L 7 5.8 C 7.3 5 7.8 4.6 8.8 4.6 L 19.2 4.6 C 20.2 4.6 20.7 5 21 5.8 L 23 10.5 L 25 13 L "
     "25 19 Z M 5.5 10.5 L 22.5 10.5 M 5 19 L 5 21 M 23 19 L 23 21 s O 7.5 14.8 1.4 f O 20.5 14.8 1.4 f",
     "M 2.5 21.5 L 2.5 13 L 4.7 10.2 L 6.7 5.4 C 7 4.4 7.7 4 8.8 4 L 19.2 4 C 20.3 4 21 4.4 21.3 5.4 L 23.3 10.2 L "
     "25.5 13 L 25.5 21.5 L 21.8 21.5 L 21.8 19.5 L 6.2 19.5 L 6.2 21.5 Z f M 7 9.8 L 8.5 6.3 L 19.5 6.3 L 21 9.8 Z x "
     "O 7.5 14.8 1.5 x O 20.5 14.8 1.5 x"},
    {"crown", 26, "M 3 7 L 8 12 L 13 4 L 18 12 L 23 7 L 21 19.5 L 5 19.5 Z s",
     "M 2.5 6 L 8 11.5 L 13 3 L 18 11.5 L 23.5 6 L 21.3 20.2 L 4.7 20.2 Z f"},
    {"scissors", 24, "O 6 6 3 s O 6 18 3 s M 8.5 7.8 L 21 17.5 M 8.5 16.2 L 21 6.5 s", 0},
    {"paintbrush", 24,
     "M 21.5 2.5 C 16 5 11.5 9 9.5 13 L 11.5 15 C 15.5 13 19 8.5 21.5 2.5 Z M 9 13.5 C 6 13.5 5.5 16 5.3 17.8 C 5 19.5 "
     "4 20.3 2.8 20.8 C 7 22.3 11.5 20.5 11 15.5 s",
     "M 22 2 C 16 4.5 11.5 8.5 9.8 12.3 L 12.2 14.7 C 16 13 19.8 8.5 22 2 Z f M 8.8 13.3 C 6 13.3 5.2 15.5 5 17.8 C "
     "4.8 19.5 3.6 20.5 2.3 21 C 7 23 12 20.8 11.3 15.8 Z f"},
    {"wrench", 24,
     "M 20.8 7 L 17.2 10 L 14 7 L 16.8 3.2 C 13 2 9.5 5 10.5 9.3 L 3.5 16.5 C 1 19.5 4.5 23 7.5 20.5 L 14.7 13.5 C 19 "
     "14.5 22 11 20.8 7 Z s",
     "M 21 6.5 L 17.2 9.8 L 14.2 6.8 L 17.3 2.9 C 13 1.5 9 4.8 9.9 9.1 L 3 16 C 0.2 19.5 4.5 23.8 8 21 L 14.9 14.1 C "
     "19.3 15 22.6 11 21 6.5 Z f"},
    {"fork.knife", 24,
     "M 5 2.5 L 5 8 C 5 11.5 11 11.5 11 8 L 11 2.5 M 8 2.5 L 8 21.5 M 18.5 21.5 L 18.5 2.5 C 15.5 4.5 14.8 9 15 13.5 L "
     "18.5 13.5 s",
     0},
    {"cup.and.saucer", 28,
     "M 4.5 5 L 20 5 L 20 11 C 20 15 17.5 17 14.5 17 L 10 17 C 7 17 4.5 15 4.5 11 Z M 20 7 C 25 6 25 13 19.5 13 M 2.5 "
     "20.5 L 22 20.5 s",
     "M 4 4.5 L 20.5 4.5 L 20.5 11 C 20.5 15.5 18 17.5 14.5 17.5 L 10 17.5 C 6.5 17.5 4 15.5 4 11 Z f M 20 7 C 25 6 25 "
     "13 19.5 13 M 2.5 20.8 L 22 20.8 s"},
    {"building.2", 28,
     "M 3.5 21 L 3.5 9.5 L 11 6.5 L 11 21 M 11 21 L 11 4 L 20 4 L 20 21 M 2 21 L 26 21 M 20 10 L 24.5 10 L 24.5 21 s M "
     "14 8 L 17 8 M 14 12 L 17 12 M 14 16 L 17 16 M 6 12.5 L 8.5 12.5 M 6 16 L 8.5 16 s",
     "M 3 21.5 L 3 9 L 10 6.3 L 10 21.5 Z M 11.2 21.5 L 11.2 3.5 L 20 3.5 L 20 21.5 Z M 21.2 21.5 L 21.2 9.5 L 25 9.5 "
     "L 25 21.5 Z f M 14 8 L 17 8 M 14 12 L 17 12 M 14 16 L 17 16 M 5.3 12.5 L 7.7 12.5 M 5.3 16 L 7.7 16 k"},
    {"trophy", 26,
     "M 7 3 L 19 3 L 19 9 C 19 13 16.5 15 13 15 C 9.5 15 7 13 7 9 Z M 7 5 L 3 5 C 3 9.5 4.5 11 7.8 11.3 M 19 5 L 23 5 "
     "C 23 9.5 21.5 11 18.2 11.3 M 13 15 L 13 19 M 8.5 21 C 8.5 19 17.5 19 17.5 21 Z s",
     "M 6.5 2.5 L 19.5 2.5 L 19.5 9 C 19.5 13.5 17 15.5 13 15.5 C 9 15.5 6.5 13.5 6.5 9 Z f M 7 5 L 3 5 C 3 9.5 4.5 11 "
     "7.8 11.3 M 19 5 L 23 5 C 23 9.5 21.5 11 18.2 11.3 M 13 15 L 13 19 s M 8 21.8 C 8 18.5 18 18.5 18 21.8 Z f"},
    {"keyboard", 30,
     "R 2.5 5.5 25 13.5 2.5 s M 9 15.5 L 21 15.5 s O 7 9 1 f O 11 9 1 f O 15 9 1 f O 19 9 1 f O 23 9 1 f O 7 12.2 1 f "
     "O 11 12.2 1 f O 15 12.2 1 f O 19 12.2 1 f O 23 12.2 1 f",
     "R 2 5 26 14.5 2.8 f M 9 15.5 L 21 15.5 k O 7 9 1.1 x O 11 9 1.1 x O 15 9 1.1 x O 19 9 1.1 x O 23 9 1.1 x O 7 "
     "12.2 1.1 x O 11 12.2 1.1 x O 15 12.2 1.1 x O 19 12.2 1.1 x O 23 12.2 1.1 x"},
    {"person.crop", 24, "O 12 7.5 4.3 s " BODY " s", "O 12 7.3 4.9 f " BODY " f"},
    {"person.3", 40,
     "O 20 8 3.8 s M 12.5 20 C 12.5 16 15 14.3 20 14.3 C 25 14.3 27.5 16 27.5 20 Z s O 8.5 9 2.9 s M 10 14.8 C 5 14.3 "
     "2.5 16 2.5 20 L 9.5 20 s O 31.5 9 2.9 s M 30 14.8 C 35 14.3 37.5 16 37.5 20 L 30.5 20 s",
     "O 20 7.8 4.4 f M 12 20.5 C 12 16 15 14 20 14 C 25 14 28 16 28 20.5 Z f O 8.5 9 3.4 f M 12.3 14.6 C 6 13.4 2 16 2 "
     "20.5 L 10.4 20.5 C 10.4 18 11 16 12.3 14.6 Z f O 31.5 9 3.4 f M 27.7 14.6 C 34 13.4 38 16 38 20.5 L 29.6 20.5 C "
     "29.6 18 29 16 27.7 14.6 Z f"},
    {"arrow.left.arrow.right", 26,
     "M 23 7.5 L 3.5 7.5 M 8 3 L 3.5 7.5 L 8 12 M 3 16.5 L 22.5 16.5 M 18 12 L 22.5 16.5 L 18 21 s", 0},
    {"arrow.up.arrow.down", 26,
     "M 8.5 21 L 8.5 3.5 M 4 8 L 8.5 3.5 L 13 8 M 17.5 3 L 17.5 20.5 M 13 16 L 17.5 20.5 L 22 16 s", 0},
    {"arrow.down.left", 22, "M 17.5 5.5 L 5 18 M 15 18.5 L 4.5 18.5 L 4.5 8 s", 0},
    {"list.number", 26,
     "M 10 6 L 23.5 6 M 10 12 L 23.5 12 M 10 18 L 23.5 18 M 3 4.5 L 4.5 3.8 L 4.5 8 M 2.8 10.6 L 5.4 10.6 L 2.8 14 L "
     "5.6 14 M 2.8 16 L 5.4 16 L 4 18 L 5.4 20 L 2.8 20 s",
     0},
    {"text.alignleft", 24, "M 3 5 L 21 5 M 3 9.7 L 14 9.7 M 3 14.3 L 21 14.3 M 3 19 L 14 19 s", 0},
    {"text.aligncenter", 24, "M 3 5 L 21 5 M 6.5 9.7 L 17.5 9.7 M 3 14.3 L 21 14.3 M 6.5 19 L 17.5 19 s", 0},
    {"text.alignright", 24, "M 3 5 L 21 5 M 10 9.7 L 21 9.7 M 3 14.3 L 21 14.3 M 10 19 L 21 19 s", 0},
    {"chart.bar", 24, "R 3 13 4 8 1 s R 10 8 4 13 1 s R 17 3 4 18 1 s",
     "R 2.3 12.3 5.4 9.4 1.2 f R 9.3 7.3 5.4 14.4 1.2 f R 16.3 2.3 5.4 19.4 1.2 f"},
    {"book", 28, BOOK " s M 14 6 L 14 20.5 s", BOOK " f " BOOK " s M 14 6 L 14 20.5 k"},
    {"newspaper", 26, "R 2.5 4 21 16.5 2.5 s R 6 8 6 5 .5 s M 15 8.5 L 20 8.5 M 15 12.5 L 20 12.5 M 6 16.7 L 20 16.7 s",
     "R 2 3.5 22 17.5 2.5 f R 6 8 6 5 .5 k M 15 8.5 L 20 8.5 M 15 12.5 L 20 12.5 M 6 16.7 L 20 16.7 k"},
    {"square.stack", 24, "R 3 9 18 12.5 2.5 s M 5.5 6 L 18.5 6 M 7.5 3 L 16.5 3 s",
     "R 2.4 8.4 19.2 13.7 2.8 f M 5.5 5.8 L 18.5 5.8 M 7.5 2.8 L 16.5 2.8 s"},
    {"square.on.square", 24,
     "R 8 8 13.5 13.5 2.5 s M 5 16 C 3.5 16 2.5 15 2.5 13.5 L 2.5 5 C 2.5 3.5 3.5 2.5 5 2.5 L 13.5 2.5 C 15 2.5 16 3.5 "
     "16 5 s",
     0},
    {"sidebar.left", 26, "R 2.5 4 21 16.5 2.5 s M 9.5 4 L 9.5 20.5 M 5 8 L 7 8 M 5 11 L 7 11 M 5 14 L 7 14 s", 0},
    {"drop", 20, DROP " s", DROP " f " DROP " s"},
    {"music.note", 20, "M 8 17.5 L 8 4.5 L 16.5 2.8 L 16.5 6.8 L 8 8.5 s O 5.6 17.8 2.8 f", 0},
    {"headphones", 24,
     "M 3.5 17 L 3.5 12.5 C 3.5 1.5 20.5 1.5 20.5 12.5 L 20.5 17 s R 3 13.5 4 7.5 1.5 f R 17 13.5 4 7.5 1.5 f", 0},
    {"tv", 28, "R 2.5 4 23 13.5 2 s M 9 20.8 L 19 20.8 s", "R 2 3.5 24 14.5 2.2 f M 9 20.8 L 19 20.8 s"},
    {"iphone", 18, "R 3.5 2 11 20 2.5 s M 7.5 4.5 L 10.5 4.5 s", 0},
    {"laptopcomputer", 32, "R 6 4.5 20 13 1.8 s M 2.5 20 L 29.5 20 s", 0},
    {"shield", 22, SHIELD " s", SHIELD " f " SHIELD " s"},
    {"checkmark.shield", 22, SHIELD " s M 7 12 L 10 15.5 L 15.5 7.8 s",
     SHIELD " f " SHIELD " s M 7 12 L 10 15.5 L 15.5 7.8 k"},
    {"delete.left", 28, DELETE " s M 12.5 8.5 L 19.5 15.5 M 19.5 8.5 L 12.5 15.5 s",
     DELETE " f " DELETE " s M 12.5 8.5 L 19.5 15.5 M 19.5 8.5 L 12.5 15.5 k"},
    {"lightbulb", 20, BULB " s M 7.5 19 L 12.5 19 M 8.5 21.7 L 11.5 21.7 s",
     BULB " f " BULB " s M 7.5 19 L 12.5 19 M 8.5 21.7 L 11.5 21.7 s"},
    {"hourglass", 20,
     "M 4 2.5 L 16 2.5 M 4 21.5 L 16 21.5 M 5 2.5 C 5 9 9 9.5 9 12 C 9 14.5 5 15 5 21.5 M 15 2.5 C 15 9 11 9.5 11 12 C "
     "11 14.5 15 15 15 21.5 s",
     0},
    {"timer", 24, "A 12 12 9 -80 235 s M 12 3 L 12 7 M 12 12.5 L 7.5 8 s O 12 12.5 1.5 f", 0},
    {"stopwatch", 24, "O 12 13.5 8 s M 12 9 L 12 13.5 M 9.5 2.5 L 14.5 2.5 M 12 2.5 L 12 5.5 M 18 6.5 L 19.5 5 s",
     "O 12 13.5 8.8 f M 9.5 2.5 L 14.5 2.5 M 12 2.5 L 12 5.5 M 18 6.5 L 19.5 5 s M 12 9 L 12 13.5 k"},
    {"alarm", 24,
     "O 12 13 7.8 s M 12 8.5 L 12 13.3 L 15 15 M 2.8 7 L 6.5 3.3 M 21.2 7 L 17.5 3.3 M 6.5 19 L 4.8 21.3 M 17.5 19 L "
     "19.2 21.3 s",
     "O 12 13 8.6 f M 2.8 7 L 6.5 3.3 M 21.2 7 L 17.5 3.3 M 6.5 19 L 4.8 21.3 M 17.5 19 L 19.2 21.3 s M 12 8.5 L 12 "
     "13.3 L 15 15 k"},
    {"briefcase", 26, "R 2.5 7 21 13.5 2.5 s M 9 7 L 9 3.5 L 17 3.5 L 17 7 M 2.5 13 L 23.5 13 s",
     "R 2 6.5 22 14.5 2.5 f M 9 7 L 9 3.5 L 17 3.5 L 17 7 s M 2 13 L 24 13 k"},
    {"sparkles", 24,
     "M 9 6 C 9.8 10.5 11.5 12.2 16 13 C 11.5 13.8 9.8 15.5 9 20 C 8.2 15.5 6.5 13.8 2 13 C 6.5 12.2 8.2 10.5 9 6 Z f "
     "M 18 2 C 18.4 4.6 19.4 5.6 22 6 C 19.4 6.4 18.4 7.4 18 10 C 17.6 7.4 16.6 6.4 14 6 C 16.6 5.6 17.6 4.6 18 2 Z f "
     "M 18.5 15.5 C 18.8 17.4 19.6 18.2 21.5 18.5 C 19.6 18.8 18.8 19.6 18.5 21.5 C 18.2 19.6 17.4 18.8 15.5 18.5 C "
     "17.4 18.2 18.2 17.4 18.5 15.5 Z f",
     0},
    {"qrcode", 24,
     "R 3 3 7 7 .6 s R 14 3 7 7 .6 s R 3 14 7 7 .6 s R 5.5 5.5 2 2 0 f R 16.5 5.5 2 2 0 f R 5.5 16.5 2 2 0 f R 13.2 "
     "13.2 3 3 0 f R 18.8 13.2 3 3 0 f R 16 16 3 3 0 f R 13.2 18.8 3 3 0 f R 18.8 18.8 3 3 0 f",
     0},
    {"arrow.down.to.line", 22, "M 11 2.5 L 11 16.5 M 5 10.8 L 11 16.8 L 17 10.8 M 3.5 21 L 18.5 21 s", 0},
    {"hand.thumbsdown", 24, THUMB_DOWN " s", THUMB_DOWN " f " THUMB_DOWN " s"},
    {"airplane", 26,
     "M 24 12 C 24 10.8 22.5 10 20.5 10 L 15.5 10 L 9.5 2.5 L 7 2.5 L 10 10 L 5.5 10 L 3.5 7.5 L 2 7.5 L 3 12 L 2 16.5 "
     "L 3.5 16.5 L 5.5 14 L 10 14 L 7 21.5 L 9.5 21.5 L 15.5 14 L 20.5 14 C 22.5 14 24 13.2 24 12 Z f",
     0},
    {"viewfinder", 24,
     "M 3 8 L 3 5 C 3 3.8 3.8 3 5 3 L 8 3 M 16 3 L 19 3 C 20.2 3 21 3.8 21 5 L 21 8 M 21 16 L 21 19 C 21 20.2 20.2 21 "
     "19 21 L 16 21 M 8 21 L 5 21 C 3.8 21 3 20.2 3 19 L 3 16 s",
     0},
    {"hammer", 24,
     "M 3.5 8.5 C 6 4 10 3 14.5 4 L 17 6.5 L 12.5 11 L 9.8 8.4 C 8 7.2 6 7.4 3.5 8.5 Z M 11.5 10 L 4 17.5 L 6.5 20 L "
     "14 12.5 s",
     "M 3 9 C 5.5 3.5 10 2.4 14.8 3.4 L 18 6.5 L 12.5 12 L 9.5 9 C 8 7.8 6 7.8 3 9 Z f M 10.7 10.8 L 3 18 L 6 21 L "
     "13.4 13.4 Z f"},
    {"play.rectangle", 26, "R 2.5 4 21 16.5 3 s M 10.5 8.3 L 16.8 12.2 L 10.5 16 Z f",
     "R 2 3.5 22 17.5 3.2 f M 10.5 8.3 L 16.8 12.2 L 10.5 16 Z x"},
    {"person.2", 32,
     "O 11 8 3.8 s M 3.5 20 C 3.5 16 6 14.3 11 14.3 C 16 14.3 18.5 16 18.5 20 Z s O 21.5 8.5 3.2 s M 21 14.3 C 26 14.3 "
     "28.5 16 28.5 20 L 22 20 s",
     "O 11 7.8 4.4 f M 3 20.5 C 3 16 6 14 11 14 C 16 14 19 16 19 20.5 Z f O 21.7 8.3 3.8 f M 20 14 C 26 13.4 29.5 16 "
     "29.5 20.5 L 20.8 20.5 C 20.8 17.5 20 15.5 18.5 14.3 Z f"},
    {"star", 24, STAR " s", STAR " f " STAR " s"},
    {"heart", 24, HEART " s", HEART " f " HEART " s"},
    {"bell", 24, BELL " s M 9.5 20 C 10 21.5 14 21.5 14.5 20 s",
     BELL " f " BELL " s M 9.5 20.2 C 10 22 14 22 14.5 20.2 Z f"},
    {"bookmark", 22, BOOKMARK " s", BOOKMARK " f " BOOKMARK " s"},
    {"tag", 24, TAG " s O 7.3 7.3 1.4 f", TAG " f " TAG " s O 7.3 7.3 1.6 x"},
    {"folder", 24, FOLDER " s M 2.5 11 L 21.5 11 s", FOLDER " f " FOLDER " s M 2.5 11 L 21.5 11 k"},
    {"doc", 24, DOC " s M 13.5 3 L 13.5 8.2 L 18.8 8.2 s", DOC " f " DOC " s M 13.5 3 L 13.5 8.2 L 18.8 8.2 k"},
    {"doc.text", 24, DOC " s M 8.5 12 L 15.5 12 M 8.5 16 L 15.5 16 s",
     DOC " f " DOC " s M 8.5 12 L 15.5 12 M 8.5 16 L 15.5 16 k"},
    {"doc.on.doc", 24, "R 8.5 7.5 11.5 14 2 s M 5 16.5 L 4 16.5 L 4 2.5 L 15.5 2.5 L 15.5 4.5 s",
     "R 8 7 12.5 15 2 f M 5.5 17 L 3.5 17 L 3.5 2 L 16 2 L 16 5 L 6 5 Z f"},
    {"tray", 26, "R 2.5 5 21 14.5 3 s M 2.5 13 L 8.5 13 C 9 16.5 17 16.5 17.5 13 L 23.5 13 s",
     "R 2 4.5 22 15.5 3 f M 2 13 L 8.5 13 C 9 16.5 17 16.5 17.5 13 L 24 13 k"},
    {"trash", 24, TRASH " s M 3.5 6.3 L 20.5 6.3 M 9 6 L 9 3.2 L 15 3.2 L 15 6 M 10 10 L 10.3 18 M 14 10 L 13.7 18 s",
     TRASH " f " TRASH " s M 3.5 6.3 L 20.5 6.3 M 9 6 L 9 3.2 L 15 3.2 L 15 6 s M 10 10 L 10.3 18 M 14 10 L 13.7 18 k"},
    {"pencil", 24, "M 4 20 L 5.2 15.8 L 17 4 L 20 7 L 8.2 18.8 Z M 14.8 6.2 L 17.8 9.2 s", 0},
    {"square.and.pencil", 26,
     "M 12 4.5 L 3.5 4.5 L 3.5 21 L 20 21 L 20 12.5 s M 9.5 15 L 10.5 11.5 L 20 2 L 22.5 4.5 L 13 14 Z s", 0},
    {"square.and.arrow.up", 24, SHARE_BOX UP_ARROW,
     SHARE_BOX "M 5 9 L 19 9 L 19 21 L 5 21 Z f M 12 15 L 12 3 k " UP_ARROW},
    {"square.and.arrow.down", 24, SHARE_BOX "M 12 3 L 12 15.5 M 8 11.8 L 12 15.8 L 16 11.8 s",
     SHARE_BOX "M 5 9 L 19 9 L 19 21 L 5 21 Z f M 12 3 L 12 15.5 M 8 11.8 L 12 15.8 L 16 11.8 k"},
    {"camera", 24, CAMERA " s O 12 13 4 s", CAMERA " f " CAMERA " s O 12 13 4 k"},
    {"video", 28, "R 2.5 5.5 16 13.5 3 s M 18.5 11 L 25.5 7 L 25.5 17.5 L 18.5 13.5 s",
     "R 2 5 17 14.5 3 f M 20 10.5 L 26 6.5 L 26 18 L 20 14 Z f"},
    {"photo", 26, "R 2.5 4 21 16.5 2.5 s O 8 9 1.8 f M 3 18 L 9.5 13 L 12.5 15.5 L 17.5 10.5 L 23 15.5 s",
     "R 2 3.5 22 17.5 3 f O 8 9 1.9 x M 2 18 L 9.5 13 L 12.5 15.5 L 17.5 10.5 L 24 16 k"},
    {"play", 22, PLAY " s", PLAY " f " PLAY " s"},
    {"pause", 20, "R 3.8 4 3.4 16 1 s R 12.8 4 3.4 16 1 s", "R 3 3.2 5 17.6 1.2 f R 12 3.2 5 17.6 1.2 f"},
    {"stop", 22, "R 3.5 4.5 15 15 2 s", "R 2.7 3.7 16.6 16.6 2.4 f"},
    {"forward", 30, "M 3 5 L 14 12 L 3 19 Z M 15.5 5 L 27 12 L 15.5 19 Z s",
     "M 3 4.5 L 15 12 L 3 19.5 Z M 15.5 4.5 L 28 12 L 15.5 19.5 Z f"},
    {"backward", 30, "M 27 5 L 16 12 L 27 19 Z M 14.5 5 L 3 12 L 14.5 19 Z s",
     "M 27 4.5 L 15 12 L 27 19.5 Z M 14.5 4.5 L 2 12 L 14.5 19.5 Z f"},
    {"speaker", 16, SPEAKER " s", SPEAKER " f " SPEAKER " s"},
    {"speaker.wave.2", 26, SPEAKER " s A 13 12 4.5 -45 45 s A 13 12 8.5 -45 45 s",
     SPEAKER " f " SPEAKER " s A 13 12 4.5 -45 45 s A 13 12 8.5 -45 45 s"},
    {"mic", 20,
     "R 6.8 2.5 6.4 12 3.2 s M 3.5 11 C 3.5 19.5 16.5 19.5 16.5 11 M 10 17.5 L 10 21.5 M 6.5 21.5 L 13.5 21.5 s",
     "R 6 2 8 13 4 f M 3.5 11 C 3.5 19.5 16.5 19.5 16.5 11 M 10 17.5 L 10 21.5 M 6.5 21.5 L 13.5 21.5 s"},
    {"phone", 24, PHONE " s", PHONE " f " PHONE " s"},
    {"envelope", 26, "R 2.5 5 21 14.5 2.5 s M 3.5 6.5 L 13 14 L 22.5 6.5 s",
     "R 2 4.5 22 15.5 2.5 f M 2.5 6 L 13 14 L 23.5 6 k"},
    {"message", 24, BUBBLE " s", BUBBLE " f " BUBBLE " s"},
    {"bubble.left", 24, BUBBLE " s", BUBBLE " f " BUBBLE " s"},
    {"calendar", 24,
     "R 3 4.5 18 16.5 2.5 s M 3 9.5 L 21 9.5 M 7.5 2.5 L 7.5 6 M 16.5 2.5 L 16.5 6 s O 8 13.5 1 f O 12 13.5 1 f O 16 "
     "13.5 1 f O 8 17 1 f O 12 17 1 f",
     0},
    {"clock", 24, "O 12 12 9.3 s M 12 6 L 12 12.5 L 7.5 12.5 s", "O 12 12 10.2 f M 12 6 L 12 12.5 L 7.5 12.5 k"},
    {"map", 26,
     "M 3 6 L 9.5 3.5 L 16.5 6 L 23 3.5 L 23 18 L 16.5 20.5 L 9.5 18 L 3 20.5 Z M 9.5 3.5 L 9.5 18 M 16.5 6 L 16.5 "
     "20.5 s",
     "M 3 6 L 9.5 3.5 L 16.5 6 L 23 3.5 L 23 18 L 16.5 20.5 L 9.5 18 L 3 20.5 Z f M 9.5 3.5 L 9.5 18 M 16.5 6 L 16.5 "
     "20.5 k"},
    {"mappin", 14, "O 7 6 3.8 f M 7 9.5 L 7 21.5 s", 0},
    {"mappin.and.ellipse", 24, PIN " s O 12 9.5 2.6 s", 0},
    {"location", 24, ARROWHEAD " s", ARROWHEAD " f " ARROWHEAD " s"},
    {"paperplane", 24, "M 21.5 2.5 L 2.5 10 L 10 13.5 L 14 21.5 Z M 21.5 2.5 L 10 13.5 s",
     "M 21.5 2.5 L 2.5 10 L 10 13.5 L 14 21.5 Z f M 21.5 2.5 L 10 13.5 k"},
    {"lock", 20, "R 3 10.5 14 10.5 2 s M 6 10.5 L 6 7 C 6 1.8 14 1.8 14 7 L 14 10.5 s",
     "R 2.5 10 15 11.5 2 f M 6 10.5 L 6 7 C 6 1.8 14 1.8 14 7 L 14 10.5 s"},
    {"lock.open", 26, "R 3 10.5 14 10.5 2 s M 14 10.5 L 14 7 C 14 1.8 22 1.8 22 7 L 22 9.5 s",
     "R 2.5 10 15 11.5 2 f M 14 10.5 L 14 7 C 14 1.8 22 1.8 22 7 L 22 9.5 s"},
    {"key", 24, KEY " s", "O 8 8 5.6 f O 6.5 6.5 1.6 x M 11.7 11.7 L 20 20 M 16.5 16.5 L 19 14 s"},
    {"eye", 24, EYE " s O 12 12 3.3 s", EYE " f " EYE " s O 12 12 3.5 k"},
    {"hand.thumbsup", 24, THUMB " s", THUMB " f " THUMB " s"},
    {"cart", 24, CART " s O 9 19.5 1.6 f O 17.5 19.5 1.6 f", CART " Z f " CART " s O 9 19.5 1.9 f O 17.5 19.5 1.9 f"},
    {"creditcard", 26, "R 2.5 5 21 14.5 2.5 s M 2.5 9.5 L 23.5 9.5 M 5.5 15.5 L 9.5 15.5 s",
     "R 2 4.5 22 15.5 2.5 f M 2 9.5 L 24 9.5 M 5.5 15.5 L 9.5 15.5 k"},
    {"gift", 24,
     "R 3 7.5 18 4 1 s M 4.5 11.5 L 4.5 21 L 19.5 21 L 19.5 11.5 M 12 7.5 L 12 21 M 12 7.5 C 9 2 4.5 4 7 7.5 M 12 7.5 "
     "C 15 2 19.5 4 17 7.5 s",
     "R 2.5 7 19 5 1 f M 4 13 L 20 13 L 20 21.5 L 4 21.5 Z f M 12 7 L 12 21.5 k M 12 7.5 C 9 2 4.5 4 7 7.5 M 12 7.5 C "
     "15 2 19.5 4 17 7.5 s"},
    {"flag", 22, FLAG " s M 5 4 L 5 21.5 s", FLAG " f " FLAG " s M 5 4 L 5 21.5 s"},
    {"paperclip", 22,
     "M 16.5 11 L 10.5 17.5 C 6 22 0.5 16.5 5 12 L 12.5 4.5 C 15.5 1.5 19.5 5.5 16.5 8.5 L 9.5 15.5 C 8 17 6 15 7.5 "
     "13.5 L 13.5 7.5 s",
     0},
    {"link", 24,
     "M 10 14 C 7.5 11.5 8.5 9.5 10.5 7.5 L 13.5 4.8 C 17.5 1.5 22.5 6.5 19.2 10.5 L 16.5 13 M 14 10 C 16.5 12.5 15.5 "
     "14.5 13.5 16.5 L 10.5 19.2 C 6.5 22.5 1.5 17.5 4.8 13.5 L 7.5 11 s",
     0},
    {"globe", 24,
     "O 12 12 9.3 s M 2.7 12 L 21.3 12 M 12 2.7 C 6 7 6 17 12 21.3 M 12 2.7 C 18 7 18 17 12 21.3 M 4.5 7 L 19.5 7 M "
     "4.5 17 L 19.5 17 s",
     0},
    {"wifi", 28, "O 14 19 1.7 f A 14 19 5.5 225 315 s A 14 19 10 225 315 s A 14 19 14.5 225 315 s", 0},
    {"bolt", 24, BOLT " s", BOLT " f " BOLT " s"},
    {"sun.max", 26, "O 13 12 4.3 s H 13 12 s", "O 13 12 5 f H 13 12 s"},
    {"moon", 24, MOON " s", MOON " f " MOON " s"},
    {"cloud", 24, CLOUD " s", CLOUD " f " CLOUD " s"},
    {"flame", 24, FLAME " s", FLAME " f " FLAME " s"},
    {"exclamationmark.triangle", 24, TRIANGLE " s M 12 9 L 12 14 s O 12 17.2 1.1 f",
     TRIANGLE " f " TRIANGLE " s M 12 9 L 12 14 k O 12 17.2 1.3 x"},
    {"rectangle.portrait.and.arrow.right", 26,
     "M 14 7 L 14 3 L 3.5 3 L 3.5 21 L 14 21 L 14 17 M 9 12 L 22.5 12 M 18.5 8 L 22.5 12 L 18.5 16 s", 0},
    {"creditcard.and.123", 26, "R 2.5 5 21 14.5 2.5 s M 2.5 9.5 L 23.5 9.5 s", 0},
    {"questionmark", 16, "T ?", 0},
    {"exclamationmark", 10, "T !", 0},
    {"info", 10, "T i", 0},
    {"circle", 24, "O 12 12 9.3 s", "O 12 12 10.2 f"},
    {"square", 24, "R 3 3 18 18 3.5 s", "R 2 2 20 20 4 f"},
    {"rectangle", 28, "R 2.5 4.5 23 15 2.5 s", "R 2 4 24 16 3 f"},
    {"app", 24, "R 3 3 18 18 5 s", "R 2 2 20 20 5.5 f"},
};

static const Symbol *find(NSString *name) {
  const char *n = name.UTF8String;
  for (size_t i = 0; n && i < sizeof symbols / sizeof *symbols; i++)
    if (!strcmp(symbols[i].name, n)) return &symbols[i];
  return NULL;
}

static CGFloat number(const char **p) {
  char *end;
  double v = strtod(*p, &end);
  *p = end;
  return v;
}

static void draw_text(CGContextRef c, const char *text, CGFloat middle, CGFloat size, int weight) {
  uint16_t chars[4];
  size_t n = 0;
  for (; text[n] && text[n] != ' ' && n < 4; n++) chars[n] = (uint8_t)text[n];
  ApxFontFace *f = [ApxFontFace systemFaceWithWeight:weight italic:NO design:ApxDesignDefault];
  CGFloat width = apx_text_width(f->font, size, chars, n, NULL);
  ApxCGContextDrawText(c, f->font, size, chars, n, middle - width / 2, 12 + f->capHeight * size / 2, 0, false);
}

// On the 24-unit grid, y down, in black over a transparent bitmap.
static void draw(CGContextRef c, const char *p, int width, CGFloat line, int weight, bool erase) {
  CGContextSetLineWidth(c, line);
  CGContextSetLineCap(c, kCGLineCapRound);
  CGContextSetLineJoin(c, kCGLineJoinRound);
  CGContextBeginPath(c);
  while (*p) {
    char op = *p++;
    CGFloat v[6];
    int n = op == 'M' || op == 'L'   ? 2
            : op == 'C'              ? 6
            : op == 'Q'              ? 4
            : op == 'O'              ? 3
            : op == 'R' || op == 'A' ? 5
            : op == 'G' || op == 'H' ? 2
                                     : 0;
    for (int i = 0; i < n; i++) v[i] = number(&p);
    switch (op) {
      case 'M': CGContextMoveToPoint(c, v[0], v[1]); break;
      case 'L': CGContextAddLineToPoint(c, v[0], v[1]); break;
      case 'Q': CGContextAddQuadCurveToPoint(c, v[0], v[1], v[2], v[3]); break;
      case 'C': CGContextAddCurveToPoint(c, v[0], v[1], v[2], v[3], v[4], v[5]); break;
      case 'Z': CGContextClosePath(c); break;
      case 'O': CGContextAddEllipseInRect(c, CGRectMake(v[0] - v[2], v[1] - v[2], 2 * v[2], 2 * v[2])); break;
      case 'R': {
        CGPathRef r = CGPathCreateWithRoundedRect(CGRectMake(v[0], v[1], v[2], v[3]), v[4], v[4], NULL);
        CGContextAddPath(c, r);
        CGPathRelease(r);
        break;
      }
      case 'A':
        CGContextMoveToPoint(c, v[0] + v[2] * cos(v[3] * M_PI / 180), v[1] + v[2] * sin(v[3] * M_PI / 180));
        CGContextAddArc(c, v[0], v[1], v[2], v[3] * M_PI / 180, v[4] * M_PI / 180, 0);
        break;
      case 'G':  // a gear's outline
        for (int i = 0; i < 32; i++) {
          CGFloat a = (i + 0.5) * M_PI / 16, r = i % 4 < 2 ? 9.6 : 7.4;
          (i ? CGContextAddLineToPoint : CGContextMoveToPoint)(c, v[0] + r * cos(a), v[1] + r * sin(a));
        }
        CGContextClosePath(c);
        break;
      case 'H':  // eight rays
        for (int i = 0; i < 8; i++) {
          CGFloat a = i * M_PI / 4;
          CGContextMoveToPoint(c, v[0] + 7.8 * cos(a), v[1] + 7.8 * sin(a));
          CGContextAddLineToPoint(c, v[0] + 9.8 * cos(a), v[1] + 9.8 * sin(a));
        }
        break;
      case 'T':
        while (*p == ' ') p++;
        draw_text(c, p, width / 2.0, 24, weight + 100 > 900 ? 900 : weight + 100);
        while (*p && *p != ' ') p++;
        break;
      case 's': case 'k': case 'f': case 'x': case 'e': {
        bool cut = op == 'k' || op == 'x';
        if (cut) CGContextSetBlendMode(c, erase ? kCGBlendModeNormal : kCGBlendModeClear);
        CGContextDrawPath(c, op == 's' || op == 'k' ? kCGPathStroke : op == 'e' ? kCGPathEOFill : kCGPathFill);
        CGContextSetBlendMode(c, erase ? kCGBlendModeClear : kCGBlendModeNormal);
        break;
      }
      default: break;
    }
  }
}

typedef struct {
  const Symbol *base;   // NULL: letters of text
  const char *box;      // "circle" or "square" around it
  bool fill, slash;
  char text[4];
  bool badge;
  const Symbol *sign;  // in the badge; NULL: only a dot
} Parsed;

static bool parse(NSString *name, Parsed *out) {
  memset(out, 0, sizeof *out);
  if ((out->base = find(name))) return true;
  NSRange at = [name rangeOfString:@".badge" options:NSBackwardsSearch];
  if (at.length) {
    NSString *base = [name substringToIndex:at.location], *rest = [name substringFromIndex:NSMaxRange(at)];
    if ([rest hasSuffix:@".fill"]) {
      base = [base stringByAppendingString:@".fill"];
      rest = [rest substringToIndex:rest.length - 5];
    }
    const Symbol *sign = rest.length ? [rest hasPrefix:@"."] ? find([rest substringFromIndex:1]) : NULL : NULL;
    if ((rest.length && !sign) || !parse(base, out)) return false;
    out->badge = true;
    out->sign = sign;
    return true;
  }
  if ([name hasSuffix:@".fill"]) {
    out->fill = true;
    name = [name substringToIndex:name.length - 5];
    if ((out->base = find(name))) return out->base->fill != NULL;
  }
  if ([name hasSuffix:@".slash"]) {
    out->slash = true;
    name = [name substringToIndex:name.length - 6];
    return (out->base = find(name)) != NULL;
  }
  if ([name hasSuffix:@".circle"])
    out->box = "circle";
  else if ([name hasSuffix:@".square"])
    out->box = "square";
  else
    return false;
  name = [name substringToIndex:name.length - 7];
  if ((out->base = find(name))) return true;
  const char *t = name.UTF8String;
  size_t n = strlen(t);
  if (n < 1 || n > 2 || (n == 2 && !(t[0] >= '0' && t[0] <= '9'))) return false;
  for (size_t i = 0; i < n; i++) out->text[i] = t[i] >= 'a' && t[i] <= 'z' ? t[i] - 32 : t[i];
  return true;
}

CGFloat ApxSymbolAspect(NSString *name) {
  Parsed s;
  if (!parse(name, &s)) return 0;
  return s.box || !s.base ? 1 : s.base->width / 24.0;
}

static void draw_badge(CGContextRef c, const Parsed *s, CGFloat line, int weight) {
  CGFloat width = s->box || !s->base ? 24 : s->base->width, k = 0.32;
  CGContextSetBlendMode(c, kCGBlendModeNormal);
  if (!s->sign) {
    CGContextTranslateCTM(c, width - 11, 0);
    draw(c, "O 5.5 5.5 5.2 x O 5.5 5.5 3.6 f", 11, line, weight, false);
    return;
  }
  CGContextTranslateCTM(c, width - 12, 12);
  draw(c, "O 6 6 7 x O 6 6 5.6 f", 12, line, weight, false);
  CGContextTranslateCTM(c, 6 - s->sign->width * k / 2, 6 - 12 * k);
  CGContextScaleCTM(c, k, k);
  CGContextSetBlendMode(c, kCGBlendModeClear);
  draw(c, s->sign->line, s->sign->width, line * 0.8 / k, weight, true);
}

void ApxDrawSymbol(CGContextRef c, NSString *name, CGRect rect, int weight) {
  static const CGFloat lines[] = {0.8, 1.1, 1.4, 1.8, 2.05, 2.3, 2.7, 3.1, 3.5};
  CGFloat line = lines[weight < 100 ? 0 : weight > 900 ? 8 : weight / 100 - 1];
  Parsed s;
  bool known = parse(name, &s);
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, rect.origin.x, rect.origin.y);
  CGContextScaleCTM(c, rect.size.height / 24, rect.size.height / 24);
  CGContextSetRGBFillColor(c, 0, 0, 0, 1);
  CGContextSetRGBStrokeColor(c, 0, 0, 0, 1);
  CGContextSaveGState(c);
  if (!known) {
    draw(c, "R 2.5 2.5 19 19 2 s", 24, 1, weight, false);
    char label[5] = {0};
    [name getCString:label maxLength:5 encoding:NSASCIIStringEncoding];
    if (!label[0])
      for (int i = 0; i < 4 && i < (int)name.length; i++)
        label[i] = [name characterAtIndex:i] < 128 ? [name characterAtIndex:i] : '?';
    draw_text(c, label, 12, 7, 500);
  } else if (s.box) {
    draw(c,
         (s.box[0] == 'c') ? (s.fill ? "O 12 12 10.2 f" : "O 12 12 9.3 s")
                           : (s.fill ? "R 2 2 20 20 4 f" : "R 3 3 18 18 3.5 s"),
         24, line, weight, false);
    if (s.fill) CGContextSetBlendMode(c, kCGBlendModeClear);
    if (s.base) {
      CGFloat k = 0.52;
      CGContextTranslateCTM(c, 12 - s.base->width * k / 2, 12 - 12 * k);
      CGContextScaleCTM(c, k, k);
      draw(c, s.base->line, s.base->width, line / k, weight, s.fill);
    } else {
      draw_text(c, s.text, 12, 14, weight + 100 > 900 ? 900 : weight + 100);
    }
  } else {
    draw(c, s.fill ? s.base->fill : s.base->line, s.base->width, line, weight, false);
    if (s.slash) {
      CGContextTranslateCTM(c, s.base->width / 2.0 - 12, 0);
      draw(c, "M 4.5 1.5 L 22.5 19.5 k M 3 3 L 21 21 s", 24, line, weight, false);
    }
  }
  CGContextRestoreGState(c);
  if (s.badge) draw_badge(c, &s, line, weight);
  CGContextRestoreGState(c);
}
