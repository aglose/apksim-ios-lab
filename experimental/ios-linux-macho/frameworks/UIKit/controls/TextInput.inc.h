// UITextInput and the edit menu's actions, included in the @implementation of UITextField and UITextView. The class
// has:
//   NSRange _sel;                                  the selection
//   UITextInputTraits *_traits;                    made when it is asked for
//   - (NSString *)_apxString;
//   - (ApxTextLayout *)_apxLaidOut;                 the text as it is laid out now
//   - (CGPoint)_apxTextOrigin;                     where that layout's origin is, in the view's coordinates
//   - (void)_apxReplace:(NSRange)r with:(id)text;  changes the text (NSString or NSAttributedString), puts the caret
//   behind
//                                                  it and tells the delegate and observers, without asking first
//   - (void)_apxSelect:(NSRange)r;                 moves the selection and tells the delegate
//   - (BOOL)_apxMayReplace:(NSRange)r with:(NSString *)text;   asks the delegate
//   - (BOOL)_apxMayEdit;                           NO: the text is only to be read, whatever the delegate says
//   - (BOOL)_apxMaySelect;                         NO: nor can the user select in it
- (UITextInputTraits *)textInputTraits { return _traits ?: (_traits = [[UITextInputTraits alloc] init]); }
- (BOOL)hasText { return [self _apxString].length > 0; }
- (void)insertText:(NSString *)text { [self _apxReplace:_sel with:text ?: @""]; }
- (void)deleteBackward {
  NSRange r = [self _apxRangeToDelete];
  if (r.length) [self _apxReplace:r with:@""];
}
- (NSRange)_apxRangeToDelete {
  if (_sel.length || !_sel.location) return _sel;
  return [[self _apxString] rangeOfComposedCharacterSequenceAtIndex:_sel.location - 1];
}
- (NSRange)_apxClamp:(NSRange)r {
  NSUInteger n = [self _apxString].length;
  r.location = MIN(r.location, n);
  r.length = MIN(r.length, n - r.location);
  return r;
}
- (NSString *)textInRange:(UITextRange *)range {
  return range ? [[self _apxString] substringWithRange:[self _apxClamp:((ApxTextRange *)range).range]] : nil;
}
- (void)replaceRange:(UITextRange *)range withText:(NSString *)text {
  if (range) [self _apxReplace:[self _apxClamp:((ApxTextRange *)range).range] with:text ?: @""];
}
- (UITextRange *)selectedTextRange { return [ApxTextRange range:_sel]; }
- (void)setSelectedTextRange:(UITextRange *)range {
  if (range) [self _apxSelect:[self _apxClamp:((ApxTextRange *)range).range]];
}
- (UITextRange *)markedTextRange { return nil; }
- (NSDictionary<NSAttributedStringKey, id> *)markedTextStyle { return nil; }
- (void)setMarkedTextStyle:(NSDictionary<NSAttributedStringKey, id> *)style {}
- (void)setMarkedText:(NSString *)text selectedRange:(NSRange)range {
  apx_gap("UITextInput setMarkedText:selectedRange:: input methods with marked text; inserted as it is");
  if (text.length) [self insertText:text];
}
- (void)unmarkText {}
- (UITextPosition *)beginningOfDocument { return [ApxTextPosition at:0]; }
- (UITextPosition *)endOfDocument { return [ApxTextPosition at:[self _apxString].length]; }
static NSUInteger position_index(UITextPosition *p) { return ((ApxTextPosition *)p).index; }
- (UITextRange *)textRangeFromPosition:(UITextPosition *)from toPosition:(UITextPosition *)to {
  if (!from || !to) return nil;
  NSUInteger a = position_index(from), b = position_index(to);
  return [ApxTextRange range:NSMakeRange(MIN(a, b), a > b ? a - b : b - a)];
}
- (UITextPosition *)positionFromPosition:(UITextPosition *)position offset:(NSInteger)offset {
  if (!position) return nil;
  NSInteger at = (NSInteger)position_index(position) + offset;
  return at < 0 || at > (NSInteger)[self _apxString].length ? nil : [ApxTextPosition at:(NSUInteger)at];
}
- (UITextPosition *)positionFromPosition:(UITextPosition *)position inDirection:(UITextLayoutDirection)direction
                                  offset:(NSInteger)offset {
  if (!position) return nil;
  if (direction == UITextLayoutDirectionLeft || direction == UITextLayoutDirectionRight) {
    NSUInteger at = position_index(position), end = [self _apxString].length;
    BOOL back = direction == UITextLayoutDirectionLeft;
    if (end && [[self _apxLaidOut] rightToLeftAtIndex:MIN(at, end - 1)]) back = !back;
    return [self positionFromPosition:position offset:back ? -offset : offset];
  }
  CGRect caret = [self caretRectForPosition:position];
  double dy = caret.size.height * offset * (direction == UITextLayoutDirectionUp ? -1 : 1);
  return [self closestPositionToPoint:CGPointMake(CGRectGetMidX(caret), CGRectGetMidY(caret) + dy)];
}
- (NSComparisonResult)comparePosition:(UITextPosition *)a toPosition:(UITextPosition *)b {
  NSUInteger x = position_index(a), y = position_index(b);
  return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
}
- (NSInteger)offsetFromPosition:(UITextPosition *)from toPosition:(UITextPosition *)to {
  return (NSInteger)position_index(to) - (NSInteger)position_index(from);
}
- (id<UITextInputTokenizer>)tokenizer {
  static char key;
  id t = objc_getAssociatedObject(self, &key);
  if (!t) {
    t = [[UITextInputStringTokenizer alloc] initWithTextInput:self];
    objc_setAssociatedObject(self, &key, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  return t;
}
- (CGRect)caretRectForPosition:(UITextPosition *)position {
  CGRect r = [[self _apxLaidOut] caretRectForIndex:MIN(position_index(position), [self _apxString].length)];
  CGPoint o = [self _apxTextOrigin];
  return CGRectMake(r.origin.x + o.x - 1, r.origin.y + o.y, 2, r.size.height);
}
- (NSArray<UITextSelectionRect *> *)selectionRectsForRange:(UITextRange *)range {
  CGPoint o = [self _apxTextOrigin];
  NSMutableArray *out = [NSMutableArray array];
  for (NSValue *v in [[self _apxLaidOut] rectsForRange:[self _apxClamp:((ApxTextRange *)range).range]])
    [out addObject:[ApxSelectionRect rect:CGRectOffset(v.CGRectValue, o.x, o.y)]];
  ((ApxSelectionRect *)out.firstObject).containsStart = YES;
  ((ApxSelectionRect *)out.lastObject).containsEnd = YES;
  return out;
}
- (CGRect)firstRectForRange:(UITextRange *)range {
  UITextSelectionRect *first = [self selectionRectsForRange:range].firstObject;
  return first ? first.rect : [self caretRectForPosition:range.start];
}
- (UITextPosition *)closestPositionToPoint:(CGPoint)point {
  CGPoint o = [self _apxTextOrigin];
  return [ApxTextPosition at:[[self _apxLaidOut] closestIndexToPoint:CGPointMake(point.x - o.x, point.y - o.y)]];
}
- (UITextRange *)characterRangeAtPoint:(CGPoint)point {
  CGPoint o = [self _apxTextOrigin];
  NSUInteger i = [[self _apxLaidOut] characterIndexAtPoint:CGPointMake(point.x - o.x, point.y - o.y)];
  return i == NSNotFound ? nil : [ApxTextRange range:[[self _apxString] rangeOfComposedCharacterSequenceAtIndex:i]];
}

- (UITextPosition *)closestPositionToPoint:(CGPoint)point withinRange:(UITextRange *)range {
  NSRange r = [self _apxClamp:((ApxTextRange *)range).range];
  NSUInteger at = position_index([self closestPositionToPoint:point]);
  return [ApxTextPosition at:MAX(r.location, MIN(at, NSMaxRange(r)))];
}
- (UITextPosition *)positionWithinRange:(UITextRange *)range farthestInDirection:(UITextLayoutDirection)direction {
  BOOL back = direction == UITextLayoutDirectionLeft || direction == UITextLayoutDirectionUp;
  return back ? range.start : range.end;
}
- (UITextRange *)characterRangeByExtendingPosition:(UITextPosition *)position
                                       inDirection:(UITextLayoutDirection)direction {
  BOOL back = direction == UITextLayoutDirectionLeft || direction == UITextLayoutDirectionUp;
  return [self textRangeFromPosition:position toPosition:back ? self.beginningOfDocument : self.endOfDocument];
}
- (NSWritingDirection)baseWritingDirectionForPosition:(UITextPosition *)position
                                          inDirection:(UITextStorageDirection)direction {
  NSUInteger n = [self _apxString].length;
  if (!n) return NSWritingDirectionNatural;
  BOOL left = [[self _apxLaidOut] rightToLeftAtIndex:MIN(position_index(position), n - 1)];
  return left ? NSWritingDirectionRightToLeft : NSWritingDirectionLeftToRight;
}
- (void)setBaseWritingDirection:(NSWritingDirection)direction forRange:(UITextRange *)range {
  apx_gap("UITextInput setBaseWritingDirection:forRange:");
}

- (void)_apxEdit:(NSRange)range with:(NSString *)text {
  if ([self _apxMayEdit] && [self _apxMayReplace:range with:text]) [self _apxReplace:range with:text];
}
// The edit menu at the selection.
- (void)_apxShowMenu {
  CGRect at = CGRectNull;
  if (_sel.length)
    for (UITextSelectionRect *r in [self selectionRectsForRange:self.selectedTextRange]) at = CGRectUnion(at, r.rect);
  else at = [self caretRectForPosition:[ApxTextPosition at:_sel.location]];
  at = CGRectIntersection(at, self.bounds);
  apx_show_edit_menu(self, CGRectIsNull(at) ? self.bounds : at, self, nil,
                     ^UIMenu *(NSArray<UIMenuElement *> *suggested) { return [self _apxEditMenu:suggested]; });
}
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
  if (action == @selector(paste:)) return [self _apxMayEdit] && UIPasteboard.generalPasteboard.hasStrings;
  if (action == @selector(copy:)) return _sel.length > 0 && !self.secureTextEntry;
  if (action == @selector(cut:)) return [self _apxMayEdit] && _sel.length > 0 && !self.secureTextEntry;
  if (action == @selector(delete:)) return [self _apxMayEdit] && _sel.length > 0;
  if (action == @selector(select:)) return [self _apxMaySelect] && !_sel.length && [self hasText];
  if (action == @selector(selectAll:)) return [self _apxMaySelect] && _sel.length < [self _apxString].length;
  if (action == @selector(useSelectionForFind:)) return _sel.length > 0 && !self.secureTextEntry && [self _apxMayFind:@selector(find:)];
  if (action == @selector(find:) || action == @selector(findAndReplace:) || action == @selector(findNext:) || action == @selector(findPrevious:))
    return [self _apxMayFind:action];
  if (action == @selector(toggleBoldface:) || action == @selector(toggleItalics:) || action == @selector(toggleUnderline:) || action == @selector(updateTextAttributesWithConversionHandler:))
    return [self _apxMayStyle] && _sel.length > 0;
  if (action == @selector(increaseSize:) || action == @selector(decreaseSize:)) return [self _apxMayStyle] && _sel.length > 0 && sender != UIMenuController.sharedMenuController;
  return [super canPerformAction:action withSender:sender];
}

// ---- What the user may do to the look of the letters ----

- (BOOL)_apxMayStyle { return self.allowsEditingTextAttributes && [self _apxMayEdit] && !self.secureTextEntry; }
- (void)updateTextAttributesWithConversionHandler:(NSDictionary<NSString *, id> * (^)(NSDictionary<NSString *, id> *))handler {
  if (!handler || !_sel.length || ![self _apxMayStyle]) return;
  NSRange r = _sel;
  NSMutableAttributedString *new = [[self.attributedText attributedSubstringFromRange:r] mutableCopy];
  [new.copy enumerateAttributesInRange:NSMakeRange(0, new.length) options:0 usingBlock:^(NSDictionary *a, NSRange at, BOOL *stop) {
    [new setAttributes:handler(a) range:at];
  }];
  [self _apxRestyle:r as:new];
}
// It is on when all of the selection has it, and else every part gets it.
- (void)_apxToggle:(UIFontDescriptorSymbolicTraits)trait {
  __block BOOL on = YES;
  UIFont *standard = self.font ?: [UIFont systemFontOfSize:17];
  [self.attributedText enumerateAttribute:NSFontAttributeName inRange:_sel options:0 usingBlock:^(UIFont *f, NSRange at, BOOL *stop) {
    if (!((f ?: standard).fontDescriptor.symbolicTraits & trait)) on = NO, *stop = YES;
  }];
  [self updateTextAttributesWithConversionHandler:^NSDictionary *(NSDictionary *a) {
    NSMutableDictionary *n = [a mutableCopy];
    UIFont *f = a[NSFontAttributeName] ?: standard;
    UIFontDescriptorSymbolicTraits t = f.fontDescriptor.symbolicTraits;
    UIFontDescriptor *d = [f.fontDescriptor fontDescriptorWithSymbolicTraits:on ? t & ~trait : t | trait];
    if (d) n[NSFontAttributeName] = [UIFont fontWithDescriptor:d size:f.pointSize];
    return n;
  }];
}
- (void)toggleBoldface:(id)sender { [self _apxToggle:UIFontDescriptorTraitBold]; }
- (void)toggleItalics:(id)sender { [self _apxToggle:UIFontDescriptorTraitItalic]; }
- (void)toggleUnderline:(id)sender {
  __block BOOL on = YES;
  [self.attributedText enumerateAttribute:NSUnderlineStyleAttributeName inRange:_sel options:0 usingBlock:^(NSNumber *n, NSRange at, BOOL *stop) {
    if (!n.integerValue) on = NO, *stop = YES;
  }];
  [self updateTextAttributesWithConversionHandler:^NSDictionary *(NSDictionary *a) {
    NSMutableDictionary *n = [a mutableCopy];
    n[NSUnderlineStyleAttributeName] = on ? nil : @(NSUnderlineStyleSingle);
    return n;
  }];
}
- (void)_apxGrow:(double)by {
  UIFont *standard = self.font ?: [UIFont systemFontOfSize:17];
  [self updateTextAttributesWithConversionHandler:^NSDictionary *(NSDictionary *a) {
    NSMutableDictionary *n = [a mutableCopy];
    UIFont *f = a[NSFontAttributeName] ?: standard;
    n[NSFontAttributeName] = [f fontWithSize:MAX(1, f.pointSize + by)];
    return n;
  }];
}
- (void)increaseSize:(id)sender { [self _apxGrow:1]; }
- (void)decreaseSize:(id)sender { [self _apxGrow:-1]; }
- (void)copy:(id)sender {
  if (_sel.length && !self.secureTextEntry)
    UIPasteboard.generalPasteboard.string = [[self _apxString] substringWithRange:_sel];
}
- (void)cut:(id)sender {
  if (![self _apxMayEdit]) return;
  [self copy:sender];
  [self delete:sender];
}
- (void)delete:(id)sender {
  if (_sel.length) [self _apxEdit:_sel with:@""];
}
- (void)paste:(id)sender {
  NSString *text = UIPasteboard.generalPasteboard.string;
  if (text.length) [self _apxEdit:_sel with:[self _apxPasted:text]];
}
- (void)selectAll:(id)sender {
  [self _apxSelect:NSMakeRange(0, [self _apxString].length)];
  if ([sender isKindOfClass:[UIMenuController class]]) [self _apxShowMenu];  // what can be done with it now
}
- (void)select:(id)sender {
  NSUInteger at = _sel.location;
  UITextRange *word = [self.tokenizer rangeEnclosingPosition:[ApxTextPosition at:at]
                                             withGranularity:UITextGranularityWord
                                                 inDirection:UITextStorageDirectionBackward];
  if (word) [self _apxSelect:((ApxTextRange *)word).range];
  if ([sender isKindOfClass:[UIMenuController class]]) [self _apxShowMenu];
}
