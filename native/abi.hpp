#pragma once
// Small Linux SDL2 and OpenGL compatibility ABI subset for runtime-only systems.
extern "C" {
struct SDL_Window;
union alignas(8) SDL_Event { unsigned type; unsigned char bytes[56]; };
int SDL_Init(unsigned);
void SDL_Quit();
const char* SDL_GetError();
SDL_Window* SDL_CreateWindow(const char*,int,int,int,int,unsigned);
void SDL_DestroyWindow(SDL_Window*);
void* SDL_GL_CreateContext(SDL_Window*);
void SDL_GL_DeleteContext(void*);
void SDL_GL_SwapWindow(SDL_Window*);
void SDL_GL_GetDrawableSize(SDL_Window*,int*,int*);
int SDL_GL_SetSwapInterval(int);
int SDL_PollEvent(SDL_Event*);
const unsigned char* SDL_GetKeyboardState(int*);
void glBegin(unsigned);
void glEnd();
void glNormal3d(double,double,double);
void glVertex3d(double,double,double);
void glTexCoord2d(double,double);
void glColor3ub(unsigned char,unsigned char,unsigned char);
void glMatrixMode(unsigned);
void glPushMatrix();
void glPopMatrix();
void glLoadIdentity();
void glLoadMatrixd(const double*);
void glRotated(double,double,double,double);
void glTranslated(double,double,double);
void glClear(unsigned);
void glClearColor(float,float,float,float);
void glViewport(int,int,int,int);
void glEnable(unsigned);
void glDisable(unsigned);
void glLightfv(unsigned,unsigned,const float*);
void glFrustum(double,double,double,double,double,double);
void glOrtho(double,double,double,double,double,double);
void glTexParameteri(unsigned,unsigned,int);
void glTexImage2D(unsigned,int,int,int,int,int,unsigned,unsigned,const void*);
void glPixelStorei(unsigned,int);
void glReadPixels(int,int,int,int,unsigned,unsigned,void*);
const unsigned char* glGetString(unsigned);
unsigned glGetError();
}
constexpr unsigned MODEL=0x1700, PROJ=0x1701, DEPTH=0xB71, LIGHT=0xB50, LAMP=0x4000,
  TEXTURE=0xDE1, RGB=0x1907, BYTE_U=0x1401, QUADS=7;
