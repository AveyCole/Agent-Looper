#include <cstdio>
#include "Web.cpp"
int main(){
 freopen("reference.bin","wb",stdout);auto p=init();
 for(int k=0;k<15;k++){
   for(int j=0;j<375;j++){
     for(int i=0;i<128;i++){
       int t=j*128+i;
       p[5*i]=((t*13%509)-254)/1024.f;
       p[5*i+1]=((t*17%257)-128)/512.f;
       p[5*i+2]=.6f;p[5*i+3]=.4f;p[5*i+4]=.5f;
     }
     render(128,k%3,k%5,(k/3)%5,k%3,k%6,100,j>250);
     fwrite(p,sizeof(float),640,stdout);
   }
 }
}