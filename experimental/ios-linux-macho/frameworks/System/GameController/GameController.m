// Names only: @available says that this system has them, and apps read the elements' names before they look for a
// controller. The classes are missing, so there never is one.
#import <Foundation/Foundation.h>

NSNotificationName const GCControllerDidConnectNotification = @"GCControllerDidConnectNotification",
                         GCControllerDidDisconnectNotification = @"GCControllerDidDisconnectNotification",
                         GCKeyboardDidConnectNotification = @"GCKeyboardDidConnectNotification",
                         GCKeyboardDidDisconnectNotification = @"GCKeyboardDidDisconnectNotification",
                         GCMouseDidConnectNotification = @"GCMouseDidConnectNotification",
                         GCMouseDidDisconnectNotification = @"GCMouseDidDisconnectNotification";
NSString *const GCInputButtonA = @"Button A", *const GCInputButtonB = @"Button B", *const GCInputButtonX = @"Button X",
                *const GCInputButtonY = @"Button Y", *const GCInputDirectionalDpad = @"Direction Pad",
                *const GCInputLeftThumbstick = @"Left Thumbstick", *const GCInputRightThumbstick = @"Right Thumbstick",
                *const GCInputLeftShoulder = @"Left Shoulder", *const GCInputRightShoulder = @"Right Shoulder",
                *const GCInputLeftTrigger = @"Left Trigger", *const GCInputRightTrigger = @"Right Trigger",
                *const GCInputLeftThumbstickButton = @"Left Thumbstick Button",
                *const GCInputRightThumbstickButton = @"Right Thumbstick Button",
                *const GCInputButtonHome = @"Button Home", *const GCInputButtonMenu = @"Button Menu",
                *const GCInputButtonOptions = @"Button Options";
NSString *const GCInputDirectionPad = @"Direction Pad", *const GCInputButtonShare = @"Button Share",
                *const GCInputXboxPaddleOne = @"Paddle 1", *const GCInputXboxPaddleTwo = @"Paddle 2",
                *const GCInputXboxPaddleThree = @"Paddle 3", *const GCInputXboxPaddleFour = @"Paddle 4",
                *const GCInputDualShockTouchpadOne = @"Touchpad 1", *const GCInputDualShockTouchpadTwo = @"Touchpad 2",
                *const GCInputDualShockTouchpadButton = @"Touchpad Button",
                *const GCInputMicroGamepadDpad = @"Direction Pad", *const GCInputMicroGamepadButtonA = @"Button A",
                *const GCInputMicroGamepadButtonX = @"Button X", *const GCInputMicroGamepadButtonMenu = @"Button Menu",
                *const GCInputDirectionalCenterButton = @"GCInputDirectionalCenterButton",
                *const GCInputDirectionalTouchSurfaceButton = @"GCInputDirectionalTouchSurfaceButton",
                *const GCInputDirectionalCardinalDpad = @"GCInputDirectionalCardinalDpad",
                *const GCInputLeftBumper = @"GCInputLeftBumper", *const GCInputRightBumper = @"GCInputRightBumper",
                *const GCInputLeftPaddle = @"GCInputLeftPaddle", *const GCInputRightPaddle = @"GCInputRightPaddle",
                *const GCInputLeftSideButton = @"GCInputLeftSideButton",
                *const GCInputRightSideButton = @"GCInputRightSideButton",
                *const GCInputSteeringWheel = @"GCInputSteeringWheel",
                *const GCInputPedalAccelerator = @"GCInputPedalAccelerator",
                *const GCInputPedalBrake = @"GCInputPedalBrake", *const GCInputPedalClutch = @"GCInputPedalClutch",
                *const GCInputShifter = @"GCInputShifter";
NSString *const GCHapticsLocalityDefault = @"GCHapticsLocalityDefault",
                *const GCHapticsLocalityAll = @"GCHapticsLocalityAll",
                *const GCHapticsLocalityHandles = @"GCHapticsLocalityHandles",
                *const GCHapticsLocalityLeftHandle = @"GCHapticsLocalityLeftHandle",
                *const GCHapticsLocalityRightHandle = @"GCHapticsLocalityRightHandle",
                *const GCHapticsLocalityTriggers = @"GCHapticsLocalityTriggers",
                *const GCHapticsLocalityLeftTrigger = @"GCHapticsLocalityLeftTrigger",
                *const GCHapticsLocalityRightTrigger = @"GCHapticsLocalityRightTrigger";
NSString *const GCProductCategoryDualShock4 = @"DualShock 4", *const GCProductCategoryDualSense = @"DualSense",
                *const GCProductCategoryMFi = @"MFi", *const GCProductCategoryXboxOne = @"Xbox One",
                *const GCProductCategoryHid = @"HID",
                *const GCProductCategoryArcadeStick = @"GCProductCategoryArcadeStick",
                *const GCProductCategoryKeyboard = @"Keyboard", *const GCProductCategoryMouse = @"Mouse",
                *const GCProductCategorySiriRemote1stGen = @"GCProductCategorySiriRemote1stGen",
                *const GCProductCategorySiriRemote2ndGen = @"GCProductCategorySiriRemote2ndGen",
                *const GCProductCategoryControlCenterRemote = @"GCProductCategoryControlCenterRemote",
                *const GCProductCategoryUniversalElectronicsRemote = @"GCProductCategoryUniversalElectronicsRemote",
                *const GCProductCategoryCoalescedRemote = @"GCProductCategoryCoalescedRemote";
NSString *const GCControllerDidBecomeCurrentNotification = @"GCControllerDidBecomeCurrentNotification",
                *const GCControllerDidStopBeingCurrentNotification = @"GCControllerDidStopBeingCurrentNotification",
                *const GCControllerUserCustomizationsDidChangeNotification =
                    @"GCControllerUserCustomizationsDidChangeNotification";
NSString *const GCMouseDidBecomeCurrentNotification = @"GCMouseDidBecomeCurrentNotification",
                *const GCMouseDidStopBeingCurrentNotification = @"GCMouseDidStopBeingCurrentNotification";
NSString *const GCRacingWheelDidConnectNotification = @"GCRacingWheelDidConnectNotification",
                *const GCRacingWheelDidDisconnectNotification = @"GCRacingWheelDidDisconnectNotification";
const float GCHapticDurationInfinite = __FLT_MAX__;
