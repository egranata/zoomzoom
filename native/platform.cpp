#include "drive.hpp"
#include "abi.hpp"
#include <algorithm>
#include <array>
#include <charconv>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <numbers>
#include <stdexcept>
#include <string_view>
#include <thread>
#include <vector>

namespace drive {
constexpr double deg=180/std::numbers::pi;
static int w=1280,h=720;
static std::array<bool,512> keys{},edge{};
int width(){return w;}
int height(){return h;}
bool key(int scancode){return keys.at(scancode);}
bool pressed(int scancode){return edge.at(scancode);}
static V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static V unit(V v){
    double len=std::hypot(v.x,v.y,v.z);
    return len>1e-9?v*(1/len):V{0,1,0};
}
void camera(V eye,V target,double fov){
    glMatrixMode(PROJ);
    glLoadIdentity();
    double top=0.12*std::tan(fov/2/deg), right=top*w/h;
    glFrustum(-right,right,-top,top,0.12,5000);
    V z=unit(eye-target);
    V x=unit(cross(std::abs(z.y)>0.999999?V{0,0,-1}:V{0,1,0},z));
    V y=cross(z,x);
    double m[]={x.x,y.x,z.x,0,x.y,y.y,z.y,0,x.z,y.z,z.z,0,0,0,0,1};
    glMatrixMode(MODEL);
    glLoadMatrixd(m);
    glTranslated(-eye.x,-eye.y,-eye.z);
    const float sun[]={0.45f,0.9f,0.25f,0}, ambient[]={0.28f,0.30f,0.33f,1},
      diffuse[]={0.64f,0.62f,0.60f,1};
    glLightfv(LAMP,0x1203,sun);
    glLightfv(LAMP,0x1200,ambient);
    glLightfv(LAMP,0x1201,diffuse);
}
void transform(V o,double yaw,double pitch,double roll){
    glPushMatrix();
    glTranslated(o.x,o.y,o.z);
    if(yaw) glRotated(yaw*deg,0,1,0);
    if(pitch) glRotated(pitch*deg,1,0,0);
    if(roll) glRotated(roll*deg,0,0,1);
}
void pop(){glPopMatrix();}
void quad(V a,V b,V c,V d,Color rgb){
    V n=unit(cross(b-a,d-a));
    glColor3ub(rgb>>16,rgb>>8,rgb);
    glBegin(QUADS);
    glNormal3d(n.x,n.y,n.z);
    glTexCoord2d(0,0);glVertex3d(a.x,a.y,a.z);
    glTexCoord2d(6,0);glVertex3d(b.x,b.y,b.z);
    glTexCoord2d(6,6);glVertex3d(c.x,c.y,c.z);
    glTexCoord2d(0,6);glVertex3d(d.x,d.y,d.z);
    glEnd();
}
void box(V p,V size,Color rgb,double yaw){
    if(yaw){transform(p,yaw);p={};}
    V x{size.x/2,0,0}, y{0,size.y/2,0}, z{0,0,size.z/2};
    auto face=[&](V o,V u,V v){quad(o-u-v,o+u-v,o+u+v,o-u+v,rgb);};
    face(p+x,y,z);face(p-x,z,y);
    face(p+y,z,x);face(p-y,x,z);
    face(p+z,x,y);face(p-z,y,x);
    if(yaw)pop();
}

static void capture(const char* path){
    std::vector<unsigned char> pixels(w*h*3);
    glPixelStorei(0xD05,1);
    glReadPixels(0,0,w,h,RGB,BYTE_U,pixels.data());
    int different=0;
    for(size_t i=3;i<pixels.size();i+=3)
        different+=pixels[i]!=pixels[0];
    if(different<100)throw std::runtime_error("blank frame");
    if(!path)return;
    std::ofstream out(path,std::ios::binary);
    out.exceptions(std::ios::badbit|std::ios::failbit);
    out<<"P6\n"<<w<<" "<<h<<"\n255\n";
    for(int j=h-1;j>=0;--j)
        out.write(reinterpret_cast<char*>(pixels.data()+j*w*3),w*3);
    out.close();
}
static int number(std::string_view s,int lo,int hi){
    int n;
    auto r=std::from_chars(s.begin(),s.end(),n);
    if(r.ec!=std::errc()||r.ptr!=s.end()||n<lo||n>hi)
        throw std::invalid_argument("invalid numeric argument");
    return n;
}
static void run(int argc,char** argv){
    bool offscreen=false;
    const char* output=nullptr;
    int limit=0;
    for(int i=1;i<argc;i++){
        std::string_view a=argv[i];
        auto arg=[&](){if(++i>=argc) throw std::invalid_argument("missing argument");return argv[i];};
        if(a=="--headless")offscreen=true;
        else if(a=="--frames")limit=number(arg(),1,10000000);
        else if(a=="--width")w=number(arg(),320,7680);
        else if(a=="--height")h=number(arg(),180,4320);
        else if(a=="--screenshot"||a=="--capture")output=arg();
        else if(a=="--help"){
            puts("drive [--headless] [--frames N] [--width W] [--height H] [--screenshot frame.ppm]");
            return;
        }else throw std::invalid_argument("unknown argument");
    }
    if(offscreen)setenv("SDL_VIDEODRIVER","offscreen",1);
    if((offscreen||output)&&!limit)limit=180;
    if(SDL_Init(32))throw std::runtime_error(SDL_GetError());
    auto window=SDL_CreateWindow("Drive",0x2fff0000,0x2fff0000,w,h,2|32);
    if(!window)throw std::runtime_error(SDL_GetError());
    auto context=SDL_GL_CreateContext(window);
    if(!context)throw std::runtime_error(SDL_GetError());
    printf("renderer=%s GL=%s\n",glGetString(0x1f01),glGetString(0x1f02));
    SDL_GL_SetSwapInterval(limit?0:1);
    glEnable(DEPTH);glEnable(LIGHT);glEnable(LAMP);glEnable(0xB57);
    glClearColor(.53f,.75f,.92f,1);
    using Clock=std::chrono::steady_clock;
    auto start=Clock::now(),last=start;
    double backlog=0;
    int frame=0;
    while(!limit||frame<limit){
        SDL_Event ev;
        bool quit=false;
        while(SDL_PollEvent(&ev))if(ev.type==0x100)quit=true;
        if(quit)break;
        int count=0;
        auto state=SDL_GetKeyboardState(&count);
        for(int i=0;i<std::min(count,512);i++){
            edge[i]=edge[i]||(!keys[i]&&state[i]);
            keys[i]=state[i];
        }
        auto now=Clock::now();
        backlog+=limit?1:std::min(6.,std::chrono::duration<double>(now-last).count()*60);
        last=now;
        while(backlog>=1){tick();edge.fill(false);--backlog;}
        SDL_GL_GetDrawableSize(window,&w,&h);
        if(w<1||h<1){std::this_thread::sleep_for(std::chrono::milliseconds(10));continue;}
        glViewport(0,0,w,h);
        glClear(0x4100);
        draw();
        ++frame;
        if(frame==limit)capture(output);
        if(glGetError())throw std::runtime_error("OpenGL error");
        SDL_GL_SwapWindow(window);
        if(!limit) std::this_thread::sleep_until(now+std::chrono::milliseconds(5));
    }
    printf("frames=%d fps=%.2f size=%dx%d\n",frame,
           frame/std::chrono::duration<double>(Clock::now()-start).count(),w,h);
    SDL_GL_DeleteContext(context);
    SDL_DestroyWindow(window);
}
}
int main(int argc,char** argv){
    try{drive::run(argc,argv);}
    catch(const std::exception& e){fprintf(stderr,"Drive: %s\n",e.what());SDL_Quit();return 1;}
    SDL_Quit();
}
