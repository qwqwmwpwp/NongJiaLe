float3 water(float3 p, float w, float shadow, float sun)
{
    float t = _Time.y;
    float2 q = p.xz;
    float ripple = field(q*float2(2.7,12)+float2(-t*.28,t*.861));
    float ripple2 = field(q*float2(5,24)+float2(t*.72,t*.47));
    float r = .65*ripple+.35*ripple2;
    float3 deep = _Deep.rgb;
    float3 shallow = _Shallow.rgb;
    float3 b = lerp(shallow,deep,saturate(.15+w*.79))*(.86+.34*step(.57,r));
    b *= lerp(float3(.48,.57,.78),float3(1,1.18,1.12),shadow*sun);
    float foam = step(w,.106+.089*r) + step(abs(w-.306-.07*sin(q.y*6+t*1.53)),.034)*step(.43,ripple);
    float flash = step(.755,r)*smoothstep(.28,.84,shadow)*sun;
    [loop] for(int i=0;i<min(8, (int)_WakeCount);i++)
    {
        float4 rippleSource=_Wake[i];
        float2 delta = q-rippleSource.xy;
        float2 dir = rippleSource.zw/max(.003,length(rippleSource.zw));
        float along=dot(delta,dir);
        float across=abs(dot(delta,float2(-dir.y,dir.x)));
        float radius = length(float2(across,along*.7+.1));
        b *= lerp(1,.46,saturate(1.1-radius*3)*step(.001,length(rippleSource.zw)));
        float white = 1-smoothstep(.012,.046,abs(across+along*.364-.134-.017*sin(19*along+t*3.3)));
        white*=smoothstep(-1.32,-.41,along)*(1-smoothstep(-.023,.19,along));
        foam += .77*white*step(.348,r)*step(.001,length(rippleSource.zw));
    }
    return b+foam*float3(.42,.68,.54)+flash*float3(.97,.915,.69)+step(.66,ripple2)*.052;
}
