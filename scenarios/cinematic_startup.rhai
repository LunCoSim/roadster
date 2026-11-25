// Interactive showcase: the regular driver owns controls, the native camera
// follower supplies the presentation view. No recorder or frozen transport.
fn simulation_dependencies(me,ctx) {
    import "./driver_setup" as driver;
    driver::simulation_dependencies(me,ctx)
}
fn on_start(me,ctx) {
    import "./driver_setup" as driver;
    driver::on_start(me,ctx);
}
// Camera possession commits after the driver's on_start command. Configure
// the follow rig only after that binding exists, and surface any rejection.
fn configure_cinematic_follow() {
    let result=cmd("SetCameraFollow",#{distance_m:14.0,
        height_m:1.0,pitch_rad:-0.2,yaw_rad:0.0,mode:"heading",damping:0.85});
    if result.ok!=true {throw("Roadster cinematic camera setup failed: "+result.to_string());}
}
fn task(me,ctx) {
    // Advance one task tick after on_start so the possession camera binding
    // has committed. A simulation-time wait would stall when the world is paused.
    seq([once(|m| {}),once(|m| configure_cinematic_follow())]);
}
fn on_event(me,evt,ctx) {
    import "./driver_setup" as driver;
    driver::on_event(me,evt,ctx);
}
