// Stand-ins for the most used SF Symbols: own simple line drawings, by the symbol's name.
//
// A drawing is a string of moves on a grid 24 high: M L C Q Z as in SVG, O x y r a circle, R x y w h r a rounded rectangle,
// A x y r a0 a1 an arc in degrees (clockwise on the screen); s strokes what was drawn, f fills it, e fills even-odd, k erases
// its line and x its inside, T c a character of the system font in the middle.
// Names are put together as in SF Symbols: BASE[.circle|.square][.fill], and BASE.slash.
#import "UIImage_Private.h"
#import "UIFont_Private.h"
#import "CoreGraphics/CGPrivate.h"
#include "apx.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { const char *name; int width; const char *line, *fill; } Symbol;  // fill NULL: only a line drawing

#define BUBBLE "M 12 4 C 6.5 4 2.5 7 2.5 11.5 C 2.5 14 3.8 16 6 17.3 L 5.2 21 L 9.5 18.7 C 10.3 18.9 11.1 19 12 19 C 17.5 19 21.5 16 21.5 11.5 C 21.5 7 17.5 4 12 4 Z"
#define HEART "M 12 20.5 C 5 15.5 2.5 12 2.5 8.5 C 2.5 5.5 4.8 3.5 7.3 3.5 C 9.3 3.5 11 4.6 12 6.3 C 13 4.6 14.7 3.5 16.7 3.5 C 19.2 3.5 21.5 5.5 21.5 8.5 C 21.5 12 19 15.5 12 20.5 Z"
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
#define MOON "M 20 14.5 C 14 17 7.5 12 9.5 3.5 C 5 5 2.8 9 3.5 13 C 4.5 18.5 10 22 15 20.3 C 17.5 19.4 19.2 17.3 20 14.5 Z"
#define CLOUD "M 7 18.5 C 4 18.5 2 16.7 2 14.2 C 2 12 3.6 10.4 5.8 10.2 C 6.4 7.2 8.8 5.2 11.8 5.2 C 15 5.2 17.4 7.2 18 10.2 C 20.4 10.4 22 12 22 14.3 C 22 16.7 20.1 18.5 17.4 18.5 Z"
#define FLAME "M 12.5 2 C 13 6 18.5 8.5 18.5 14.5 C 18.5 19 15.5 21.8 12 21.8 C 8.3 21.8 5.5 19 5.5 15 C 5.5 12 7 10 8 8.5 C 8.6 10 9.2 11 10.2 11.5 C 10 8 10.5 4.5 12.5 2 Z"
#define PHONE "M 6.5 3 L 9.5 7.8 L 7.6 10 C 9 13 11 15 14 16.4 L 16.2 14.5 L 21 17.5 C 20.5 20 18.8 21 16.8 21 C 9.5 21 3 14.5 3 7.2 C 3 5.2 4 3.5 6.5 3 Z"
#define SPEAKER "M 3 9 L 7 9 L 12.5 4.5 L 12.5 19.5 L 7 15 L 3 15 Z"
#define PLAY "M 6 3.5 L 20.5 12 L 6 20.5 Z"
#define THUMB "M 8 11 L 12 3 C 14 3 14.8 4.3 14.4 6.2 L 13.6 9.5 L 19 9.5 C 20.8 9.5 21.3 11 20.8 12.5 L 18.8 18.5 C 18.4 19.8 17.6 20.5 16.2 20.5 L 8 20.5 Z M 3 11 L 5.5 11 L 5.5 20.5 L 3 20.5 Z"
#define CART "M 1.5 4 L 5 4 L 7.5 15.5 L 19 15.5 L 21.5 7 L 5.7 7"
#define PIN "M 12 22 C 8 16.5 5 13.5 5 9.5 C 5 5.5 8 2.5 12 2.5 C 16 2.5 19 5.5 19 9.5 C 19 13.5 16 16.5 12 22 Z"
#define ARROWHEAD "M 21 3 L 3 10.8 L 11.2 12.8 L 13.2 21 Z"
#define TRIANGLE "M 12 3 L 22 20.5 L 2 20.5 Z"
#define UP_ARROW "M 12 15 L 12 3 M 8 6.8 L 12 2.8 L 16 6.8 s "
#define FLAG "M 5 4 C 9 2 12 6 19 4 L 19 14 C 12 16 9 12 5 14 Z"
#define KEY "O 8 8 5 M 11.7 11.7 L 20 20 M 16.5 16.5 L 19 14"
#define EYE "M 1.5 12 C 6 5 18 5 22.5 12 C 18 19 6 19 1.5 12 Z"
#define SHARE_BOX "M 8.5 9 L 5 9 L 5 21 L 19 21 L 19 9 L 15.5 9 s "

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
    {"arrow.triangle.2.circlepath", 26, "A 13 12 8 200 340 s A 13 12 8 20 160 s M 23.5 5.5 L 22 11 L 17.5 8 Z f M 2.5 18.5 L 4 13 L 8.5 16 Z f", 0},
    {"arrow.uturn.backward", 24, "M 8 3.5 L 3.5 8 L 8 12.5 M 4 8 L 15 8 C 22.5 8 22.5 19.5 15 19.5 L 10 19.5 s", 0},
    {"arrow.uturn.left", 24, "M 8 3.5 L 3.5 8 L 8 12.5 M 4 8 L 15 8 C 22.5 8 22.5 19.5 15 19.5 L 10 19.5 s", 0},
    {"magnifyingglass", 24, "O 10 10 7 s M 15.2 15.2 L 21 21 s", 0},
    {"line.horizontal.3", 24, "M 3 6 L 21 6 M 3 12 L 21 12 M 3 18 L 21 18 s", 0},
    {"line.3.horizontal", 24, "M 3 6 L 21 6 M 3 12 L 21 12 M 3 18 L 21 18 s", 0},
    {"line.3.horizontal.decrease", 24, "M 3 6 L 21 6 M 6 12 L 18 12 M 9.5 18 L 14.5 18 s", 0},
    {"list.bullet", 26, "M 8.5 6 L 23.5 6 M 8.5 12 L 23.5 12 M 8.5 18 L 23.5 18 s O 3.6 6 1.4 f O 3.6 12 1.4 f O 3.6 18 1.4 f", 0},
    {"list.dash", 26, "M 8.5 6 L 23.5 6 M 8.5 12 L 23.5 12 M 8.5 18 L 23.5 18 M 2.5 6 L 4 6 M 2.5 12 L 4 12 M 2.5 18 L 4 18 s", 0},
    {"ellipsis", 24, "O 5 12 1.9 f O 12 12 1.9 f O 19 12 1.9 f", 0},
    {"slider.horizontal.3", 26, "M 2.5 6 L 14 6 M 19 6 L 23.5 6 M 2.5 12 L 6 12 M 11 12 L 23.5 12 M 2.5 18 L 14 18 M 19 18 L 23.5 18 s O 16.5 6 2.4 s O 8.5 12 2.4 s O 16.5 18 2.4 s", 0},
    {"square.grid.2x2", 24, "R 3 3 7.5 7.5 1.5 s R 13.5 3 7.5 7.5 1.5 s R 3 13.5 7.5 7.5 1.5 s R 13.5 13.5 7.5 7.5 1.5 s",
     "R 2.2 2.2 9 9 2 f R 12.8 2.2 9 9 2 f R 2.2 12.8 9 9 2 f R 12.8 12.8 9 9 2 f"},
    {"gear", 26, "G 13 12 s O 13 12 3.4 s", "G 13 12 f O 13 12 3.4 x"},
    {"gearshape", 26, "G 13 12 s O 13 12 3.4 s", "G 13 12 f O 13 12 3.4 x"},
    {"house", 26, "M 2.5 12 L 13 3 L 23.5 12 M 5.5 10 L 5.5 20.8 L 20.5 20.8 L 20.5 10 M 10.5 20.8 L 10.5 14.5 L 15.5 14.5 L 15.5 20.8 s",
     "M 13 2.8 L 24 12.4 L 21 12.4 L 21 21.5 L 15.8 21.5 L 15.8 14.5 L 10.2 14.5 L 10.2 21.5 L 5 21.5 L 5 12.4 L 2 12.4 Z f"},
    {"person", 24, "O 12 7.5 4.3 s " BODY " s", "O 12 7.3 4.9 f " BODY " f"},
    {"person.2", 32, "O 11 8 3.8 s M 3.5 20 C 3.5 16 6 14.3 11 14.3 C 16 14.3 18.5 16 18.5 20 Z s O 21.5 8.5 3.2 s M 21 14.3 C 26 14.3 28.5 16 28.5 20 L 22 20 s",
     "O 11 7.8 4.4 f M 3 20.5 C 3 16 6 14 11 14 C 16 14 19 16 19 20.5 Z f O 21.7 8.3 3.8 f M 20 14 C 26 13.4 29.5 16 29.5 20.5 L 20.8 20.5 C 20.8 17.5 20 15.5 18.5 14.3 Z f"},
    {"star", 24, STAR " s", STAR " f " STAR " s"},
    {"heart", 24, HEART " s", HEART " f " HEART " s"},
    {"bell", 24, BELL " s M 9.5 20 C 10 21.5 14 21.5 14.5 20 s", BELL " f " BELL " s M 9.5 20.2 C 10 22 14 22 14.5 20.2 Z f"},
    {"bookmark", 22, BOOKMARK " s", BOOKMARK " f " BOOKMARK " s"},
    {"tag", 24, TAG " s O 7.3 7.3 1.4 f", TAG " f " TAG " s O 7.3 7.3 1.6 x"},
    {"folder", 24, FOLDER " s M 2.5 11 L 21.5 11 s", FOLDER " f " FOLDER " s M 2.5 11 L 21.5 11 k"},
    {"doc", 24, DOC " s M 13.5 3 L 13.5 8.2 L 18.8 8.2 s", DOC " f " DOC " s M 13.5 3 L 13.5 8.2 L 18.8 8.2 k"},
    {"doc.text", 24, DOC " s M 8.5 12 L 15.5 12 M 8.5 16 L 15.5 16 s", DOC " f " DOC " s M 8.5 12 L 15.5 12 M 8.5 16 L 15.5 16 k"},
    {"doc.on.doc", 24, "R 8.5 7.5 11.5 14 2 s M 5 16.5 L 4 16.5 L 4 2.5 L 15.5 2.5 L 15.5 4.5 s", "R 8 7 12.5 15 2 f M 5.5 17 L 3.5 17 L 3.5 2 L 16 2 L 16 5 L 6 5 Z f"},
    {"tray", 26, "R 2.5 5 21 14.5 3 s M 2.5 13 L 8.5 13 C 9 16.5 17 16.5 17.5 13 L 23.5 13 s", "R 2 4.5 22 15.5 3 f M 2 13 L 8.5 13 C 9 16.5 17 16.5 17.5 13 L 24 13 k"},
    {"trash", 24, TRASH " s M 3.5 6.3 L 20.5 6.3 M 9 6 L 9 3.2 L 15 3.2 L 15 6 M 10 10 L 10.3 18 M 14 10 L 13.7 18 s",
     TRASH " f " TRASH " s M 3.5 6.3 L 20.5 6.3 M 9 6 L 9 3.2 L 15 3.2 L 15 6 s M 10 10 L 10.3 18 M 14 10 L 13.7 18 k"},
    {"pencil", 24, "M 4 20 L 5.2 15.8 L 17 4 L 20 7 L 8.2 18.8 Z M 14.8 6.2 L 17.8 9.2 s", 0},
    {"square.and.pencil", 26, "M 12 4.5 L 3.5 4.5 L 3.5 21 L 20 21 L 20 12.5 s M 9.5 15 L 10.5 11.5 L 20 2 L 22.5 4.5 L 13 14 Z s", 0},
    {"square.and.arrow.up", 24, SHARE_BOX UP_ARROW, SHARE_BOX "M 5 9 L 19 9 L 19 21 L 5 21 Z f M 12 15 L 12 3 k " UP_ARROW},
    {"square.and.arrow.down", 24, SHARE_BOX "M 12 3 L 12 15.5 M 8 11.8 L 12 15.8 L 16 11.8 s", SHARE_BOX "M 5 9 L 19 9 L 19 21 L 5 21 Z f M 12 3 L 12 15.5 M 8 11.8 L 12 15.8 L 16 11.8 k"},
    {"camera", 24, CAMERA " s O 12 13 4 s", CAMERA " f " CAMERA " s O 12 13 4 k"},
    {"video", 28, "R 2.5 5.5 16 13.5 3 s M 18.5 11 L 25.5 7 L 25.5 17.5 L 18.5 13.5 s", "R 2 5 17 14.5 3 f M 20 10.5 L 26 6.5 L 26 18 L 20 14 Z f"},
    {"photo", 26, "R 2.5 4 21 16.5 2.5 s O 8 9 1.8 f M 3 18 L 9.5 13 L 12.5 15.5 L 17.5 10.5 L 23 15.5 s", "R 2 3.5 22 17.5 3 f O 8 9 1.9 x M 2 18 L 9.5 13 L 12.5 15.5 L 17.5 10.5 L 24 16 k"},
    {"play", 22, PLAY " s", PLAY " f " PLAY " s"},
    {"pause", 20, "R 3.8 4 3.4 16 1 s R 12.8 4 3.4 16 1 s", "R 3 3.2 5 17.6 1.2 f R 12 3.2 5 17.6 1.2 f"},
    {"stop", 22, "R 3.5 4.5 15 15 2 s", "R 2.7 3.7 16.6 16.6 2.4 f"},
    {"forward", 30, "M 3 5 L 14 12 L 3 19 Z M 15.5 5 L 27 12 L 15.5 19 Z s", "M 3 4.5 L 15 12 L 3 19.5 Z M 15.5 4.5 L 28 12 L 15.5 19.5 Z f"},
    {"backward", 30, "M 27 5 L 16 12 L 27 19 Z M 14.5 5 L 3 12 L 14.5 19 Z s", "M 27 4.5 L 15 12 L 27 19.5 Z M 14.5 4.5 L 2 12 L 14.5 19.5 Z f"},
    {"speaker", 16, SPEAKER " s", SPEAKER " f " SPEAKER " s"},
    {"speaker.wave.2", 26, SPEAKER " s A 13 12 4.5 -45 45 s A 13 12 8.5 -45 45 s", SPEAKER " f " SPEAKER " s A 13 12 4.5 -45 45 s A 13 12 8.5 -45 45 s"},
    {"mic", 20, "R 6.8 2.5 6.4 12 3.2 s M 3.5 11 C 3.5 19.5 16.5 19.5 16.5 11 M 10 17.5 L 10 21.5 M 6.5 21.5 L 13.5 21.5 s",
     "R 6 2 8 13 4 f M 3.5 11 C 3.5 19.5 16.5 19.5 16.5 11 M 10 17.5 L 10 21.5 M 6.5 21.5 L 13.5 21.5 s"},
    {"phone", 24, PHONE " s", PHONE " f " PHONE " s"},
    {"envelope", 26, "R 2.5 5 21 14.5 2.5 s M 3.5 6.5 L 13 14 L 22.5 6.5 s", "R 2 4.5 22 15.5 2.5 f M 2.5 6 L 13 14 L 23.5 6 k"},
    {"message", 24, BUBBLE " s", BUBBLE " f " BUBBLE " s"},
    {"bubble.left", 24, BUBBLE " s", BUBBLE " f " BUBBLE " s"},
    {"calendar", 24, "R 3 4.5 18 16.5 2.5 s M 3 9.5 L 21 9.5 M 7.5 2.5 L 7.5 6 M 16.5 2.5 L 16.5 6 s O 8 13.5 1 f O 12 13.5 1 f O 16 13.5 1 f O 8 17 1 f O 12 17 1 f", 0},
    {"clock", 24, "O 12 12 9.3 s M 12 6 L 12 12.5 L 7.5 12.5 s", "O 12 12 10.2 f M 12 6 L 12 12.5 L 7.5 12.5 k"},
    {"map", 26, "M 3 6 L 9.5 3.5 L 16.5 6 L 23 3.5 L 23 18 L 16.5 20.5 L 9.5 18 L 3 20.5 Z M 9.5 3.5 L 9.5 18 M 16.5 6 L 16.5 20.5 s",
     "M 3 6 L 9.5 3.5 L 16.5 6 L 23 3.5 L 23 18 L 16.5 20.5 L 9.5 18 L 3 20.5 Z f M 9.5 3.5 L 9.5 18 M 16.5 6 L 16.5 20.5 k"},
    {"mappin", 14, "O 7 6 3.8 f M 7 9.5 L 7 21.5 s", 0},
    {"mappin.and.ellipse", 24, PIN " s O 12 9.5 2.6 s", 0},
    {"location", 24, ARROWHEAD " s", ARROWHEAD " f " ARROWHEAD " s"},
    {"paperplane", 24, "M 21.5 2.5 L 2.5 10 L 10 13.5 L 14 21.5 Z M 21.5 2.5 L 10 13.5 s", "M 21.5 2.5 L 2.5 10 L 10 13.5 L 14 21.5 Z f M 21.5 2.5 L 10 13.5 k"},
    {"lock", 20, "R 3 10.5 14 10.5 2 s M 6 10.5 L 6 7 C 6 1.8 14 1.8 14 7 L 14 10.5 s", "R 2.5 10 15 11.5 2 f M 6 10.5 L 6 7 C 6 1.8 14 1.8 14 7 L 14 10.5 s"},
    {"lock.open", 26, "R 3 10.5 14 10.5 2 s M 14 10.5 L 14 7 C 14 1.8 22 1.8 22 7 L 22 9.5 s", "R 2.5 10 15 11.5 2 f M 14 10.5 L 14 7 C 14 1.8 22 1.8 22 7 L 22 9.5 s"},
    {"key", 24, KEY " s", "O 8 8 5.6 f O 6.5 6.5 1.6 x M 11.7 11.7 L 20 20 M 16.5 16.5 L 19 14 s"},
    {"eye", 24, EYE " s O 12 12 3.3 s", EYE " f " EYE " s O 12 12 3.5 k"},
    {"hand.thumbsup", 24, THUMB " s", THUMB " f " THUMB " s"},
    {"cart", 24, CART " s O 9 19.5 1.6 f O 17.5 19.5 1.6 f", CART " Z f " CART " s O 9 19.5 1.9 f O 17.5 19.5 1.9 f"},
    {"creditcard", 26, "R 2.5 5 21 14.5 2.5 s M 2.5 9.5 L 23.5 9.5 M 5.5 15.5 L 9.5 15.5 s", "R 2 4.5 22 15.5 2.5 f M 2 9.5 L 24 9.5 M 5.5 15.5 L 9.5 15.5 k"},
    {"gift", 24, "R 3 7.5 18 4 1 s M 4.5 11.5 L 4.5 21 L 19.5 21 L 19.5 11.5 M 12 7.5 L 12 21 M 12 7.5 C 9 2 4.5 4 7 7.5 M 12 7.5 C 15 2 19.5 4 17 7.5 s",
     "R 2.5 7 19 5 1 f M 4 13 L 20 13 L 20 21.5 L 4 21.5 Z f M 12 7 L 12 21.5 k M 12 7.5 C 9 2 4.5 4 7 7.5 M 12 7.5 C 15 2 19.5 4 17 7.5 s"},
    {"flag", 22, FLAG " s M 5 4 L 5 21.5 s", FLAG " f " FLAG " s M 5 4 L 5 21.5 s"},
    {"paperclip", 22, "M 16.5 11 L 10.5 17.5 C 6 22 0.5 16.5 5 12 L 12.5 4.5 C 15.5 1.5 19.5 5.5 16.5 8.5 L 9.5 15.5 C 8 17 6 15 7.5 13.5 L 13.5 7.5 s", 0},
    {"link", 24, "M 10 14 C 7.5 11.5 8.5 9.5 10.5 7.5 L 13.5 4.8 C 17.5 1.5 22.5 6.5 19.2 10.5 L 16.5 13 M 14 10 C 16.5 12.5 15.5 14.5 13.5 16.5 L 10.5 19.2 C 6.5 22.5 1.5 17.5 4.8 13.5 L 7.5 11 s", 0},
    {"globe", 24, "O 12 12 9.3 s M 2.7 12 L 21.3 12 M 12 2.7 C 6 7 6 17 12 21.3 M 12 2.7 C 18 7 18 17 12 21.3 M 4.5 7 L 19.5 7 M 4.5 17 L 19.5 17 s", 0},
    {"wifi", 28, "O 14 19 1.7 f A 14 19 5.5 225 315 s A 14 19 10 225 315 s A 14 19 14.5 225 315 s", 0},
    {"bolt", 24, BOLT " s", BOLT " f " BOLT " s"},
    {"sun.max", 26, "O 13 12 4.3 s H 13 12 s", "O 13 12 5 f H 13 12 s"},
    {"moon", 24, MOON " s", MOON " f " MOON " s"},
    {"cloud", 24, CLOUD " s", CLOUD " f " CLOUD " s"},
    {"flame", 24, FLAME " s", FLAME " f " FLAME " s"},
    {"exclamationmark.triangle", 24, TRIANGLE " s M 12 9 L 12 14 s O 12 17.2 1.1 f", TRIANGLE " f " TRIANGLE " s M 12 9 L 12 14 k O 12 17.2 1.3 x"},
    {"rectangle.portrait.and.arrow.right", 26, "M 14 7 L 14 3 L 3.5 3 L 3.5 21 L 14 21 L 14 17 M 9 12 L 22.5 12 M 18.5 8 L 22.5 12 L 18.5 16 s", 0},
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
    int n = op == 'M' || op == 'L' ? 2 : op == 'C' ? 6 : op == 'Q' ? 4 : op == 'O' ? 3 : op == 'R' || op == 'A' ? 5 : op == 'G' || op == 'H' ? 2 : 0;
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
        if (*p) p++;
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
} Parsed;

static bool parse(NSString *name, Parsed *out) {
  memset(out, 0, sizeof *out);
  if ((out->base = find(name))) return true;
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
  if ([name hasSuffix:@".circle"]) out->box = "circle"; else if ([name hasSuffix:@".square"]) out->box = "square"; else return false;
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
  if (!known) {
    draw(c, "R 2.5 2.5 19 19 2 s", 24, 1, weight, false);
    char label[5] = {0};
    [name getCString:label maxLength:5 encoding:NSASCIIStringEncoding];
    if (!label[0])
      for (int i = 0; i < 4 && i < (int)name.length; i++) label[i] = [name characterAtIndex:i] < 128 ? [name characterAtIndex:i] : '?';
    draw_text(c, label, 12, 7, 500);
  } else if (s.box) {
    draw(c, (s.box[0] == 'c') ? (s.fill ? "O 12 12 10.2 f" : "O 12 12 9.3 s") : (s.fill ? "R 2 2 20 20 4 f" : "R 3 3 18 18 3.5 s"), 24, line, weight, false);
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
}
