#pragma once
namespace drive {
struct V { double x,y,z; };
using Color=unsigned; // 0xRRGGBB
inline V operator+(V a,V b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
inline V operator-(V a,V b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
inline V operator*(V a,double s){return {a.x*s,a.y*s,a.z*s};}
void camera(V eye,V target,double fov=55);
void box(V center,V size,Color rgb,double yaw=0);
void quad(V a,V b,V c,V d,Color rgb);
void text(int x,int y,const char* label,int scale=2,Color rgb=0xffffff);
void transform(V origin,double yaw,double pitch=0,double roll=0);
void pop();
bool key(int scancode);
bool pressed(int scancode);
int width();
int height();
void tick(); // exactly 60 Hz
void draw();
}
