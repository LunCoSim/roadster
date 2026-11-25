// Automatically evaluated for the selected subject, including while paused.
// Native camera code owns interpolation, BigSpace conversion and obstruction.
fn follow_camera(ctx) {
    if ctx.subject_name==() || !ctx.subject_name.contains("Roadster") {return #{};}
    let p=ctx.settings;
    // Keep an operator's full-body or stabilized choice. In the default heading
    // mode the camera turns with the car while this policy adds ramp framing.
    if p.attitude=="body" || !p.track_heading {return #{};}
    let up=max(-1.0,min(1.0,ctx.subject_up[1]));
    let forward_y=max(-1.0,min(1.0,ctx.subject_forward[1]));
    // Ease into the side view early enough for the native obstruction solver
    // to clear the return lip. Forward elevation is unchanged by roll.
    let climb_t=max(0.0,min(1.0,(abs(forward_y)-0.035)/0.42));
    let climb=climb_t*climb_t*(3.0-2.0*climb_t);
    // Hold the side view through the inverted part, where forward elevation
    // alone reads as level. This factor also eases the return to the rear view.
    let inverted_t=max(0.0,min(1.0,(-up-0.05)/0.65));
    let inverted=inverted_t*inverted_t*(3.0-2.0*inverted_t);
    let ramp=max(climb,inverted);
    // A zero factor restores the operator's ordinary behind-the-car framing.
    // The side offset stays relative to heading; native collision owns clearance.
    #{attitude:"heading",track_heading:true,yaw:p.yaw+1.35*ramp,pitch:p.pitch*(1.0-ramp),
      height:p.height*(1.0-ramp)}
}
