#include "drive.hpp"
#include "../native/abi.hpp"
#include <vector>
#include <cstdio>
#include <stdexcept>
namespace drive {
static double height_m=4, speed=0;
static int ticks=0;
void tick() {
    speed-=9.81/60;
    height_m+=speed/60;
    if(height_m<=0.5) {
        height_m=0.5;
        speed=speed < -0.3 ? -0.32*speed : 0;
    }
    if(++ticks==180) {
        std::printf("ticks=%d body_y=%.6f velocity=%.6f\n",ticks,height_m,speed);
        if(height_m!=0.5 || speed!=0) throw std::runtime_error("body did not settle");
    }
}
void draw() {
    camera({4,3,6},{0,1,0});
    static const unsigned char tiles[]={110,135,118,65,86,78,65,86,78,110,135,118};
    glEnable(TEXTURE);
    glPixelStorei(0xCF5,1);
    glTexImage2D(TEXTURE,0,RGB,2,2,0,RGB,BYTE_U,tiles);
    glTexParameteri(TEXTURE,0x2801,0x2600);
    glTexParameteri(TEXTURE,0x2800,0x2600);
    quad({-6,0,6},{6,0,6},{6,0,-6},{-6,0,-6},0xffffff);
    glDisable(TEXTURE);
    box({0,height_m,0},{1,1,1},0xf58632);
    if(ticks==180) {
        // Read the center square so extreme aspect ratios still cover the subject.
        int side=std::min(width(),height());
        std::vector<unsigned char> pixels(side*side*3);
        glPixelStorei(0xD05,1);
        glReadPixels((width()-side)/2,(height()-side)/2,side,side,RGB,BYTE_U,pixels.data());
        int dark=0,light=0,body=0;
        for(size_t i=0;i<pixels.size();i+=3) {
            int r=pixels[i],g=pixels[i+1],b=pixels[i+2];
            if(g>r && g>b) (g<110?dark:light)++;
            if(r>g && g>b) body++;
        }
        if(dark<100 || light<100 || body<100) throw std::runtime_error("missing checkerboard or body");
    }
    text(16,16,"DRIVE / ENGINE TEST",2,0x102a40);
}
}
