#include "drive.hpp"
#include "../native/abi.hpp"
#include <cctype>
#include <string_view>

namespace drive {
// Five columns per glyph, least significant bit at the top.
static constexpr std::string_view alphabet="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-.:/+!";
static constexpr unsigned char font[][5]={
{62,81,73,69,62},{0,66,127,64,0},{98,81,73,73,70},{34,65,73,73,54},
{24,20,18,127,16},{39,69,69,69,57},{60,74,73,73,48},{1,113,9,5,3},
{54,73,73,73,54},{6,73,73,41,30},
{126,9,9,9,126},{127,73,73,73,54},{62,65,65,65,34},{127,65,65,34,28},
{127,73,73,73,65},{127,9,9,9,1},{62,65,73,73,122},{127,8,8,8,127},
{0,65,127,65,0},{32,64,65,63,1},{127,8,20,34,65},{127,64,64,64,64},
{127,2,12,2,127},{127,4,8,16,127},{62,65,65,65,62},{127,9,9,9,6},
{62,65,81,33,94},{127,9,25,41,70},{38,73,73,73,50},{1,1,127,1,1},
{63,64,64,64,63},{31,32,64,32,31},{127,32,24,32,127},{99,20,8,20,99},
{3,4,120,4,3},{97,81,73,69,67},
{8,8,8,8,8},{0,96,96,0,0},{0,54,54,0,0},{64,48,8,6,1},{8,8,62,8,8},{0,0,95,0,0}};
static_assert(sizeof(font)/5==alphabet.size());
void text(int x,int y,const char* label,int s,Color c){
    glMatrixMode(PROJ); glPushMatrix(); glLoadIdentity();
    glOrtho(0,width(),height(),0,-1,1);
    glMatrixMode(MODEL); glPushMatrix(); glLoadIdentity();
    glDisable(DEPTH); glDisable(LIGHT);
    glColor3ub(c>>16,(c>>8)&255,c&255);
    glBegin(QUADS);
    for(;*label; ++label,x+=6*s){
        auto n=alphabet.find(char(std::toupper((unsigned char)*label)));
        if(n==alphabet.npos) continue;
        for(int i=0;i<5;i++) for(int j=0;j<7;j++){
            if(!(font[n][i]&(1<<j))) continue;
            int a=x+i*s,b=y+j*s;
            glVertex3d(a,b,0); glVertex3d(a,b+s,0);
            glVertex3d(a+s,b+s,0); glVertex3d(a+s,b,0);
        }
    }
    glEnd(); glEnable(DEPTH); glEnable(LIGHT);
    glPopMatrix(); glMatrixMode(PROJ); glPopMatrix(); glMatrixMode(MODEL);
}
}
