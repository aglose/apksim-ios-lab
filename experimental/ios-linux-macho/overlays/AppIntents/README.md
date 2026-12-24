# Intent, widget and Live Activity support

The runner keeps the app's own values and can call an app's `perform()` directly. It does not register system
shortcuts, run intent extensions or provide Siri. The public interfaces follow Apple's documentation for
[AppIntent](https://developer.apple.com/documentation/appintents/appintent),
[INInteraction](https://developer.apple.com/documentation/intents/ininteraction),
[WidgetCenter](https://developer.apple.com/documentation/widgetkit/widgetcenter) and
[Activity](https://developer.apple.com/documentation/activitykit/activity).

- App Intents has the common parameter wrappers, enum and entity descriptions, queries, summaries, result
  values and shortcut phrases. The metadata is stored for the app. Parameter prompts, input controls, resolution,
  Siri donations and requests to continue in the foreground cannot run. A missing required value reports a gap
  and stops the app. The default persistent identifier uses the qualified type name. Option bits, the default
  shortcut color and execution targets are local choices. They do not configure a system service.
- Intents has Objective-C values for interactions, shortcuts, people, messages, media and resolution results.
  Siri authorization is restricted. Donations and deletions report a gap and complete with an unsupported
  feature error. Deferred localization reports a gap and resolves in the app. There is no image rendering,
  Siri vocabulary, media service or intent routing.
- WidgetKit keeps entries, dates, policies, provider protocols and relevance values. There are no configured
  widgets. Requests to reload timelines and controls report gaps. See [WidgetKit](../WidgetKit/README.md)
  for configuration builders, Dynamic Island regions, controls and view modifiers.
- ActivityKit reports that Live Activities are disabled and has no active activities. A request reports a gap
  and throws `ActivityAuthorizationError.unsupported`. There is no activity or push delivery service.

`swift/fixtures/CheckActivities` builds locally and with Xcode. It constructs and changes app intent parameters,
calls the app's intent, builds a shortcut, uses SiriKit media values, builds a timeline and checks the disabled
service paths. The expected gaps are in its `check.py`. The Swift symbol lists in `build/swift/symbols` show
which imports can bind. A matching name alone says nothing about whether the operation is implemented.
