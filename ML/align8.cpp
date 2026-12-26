// Marginalize all contiguous, nonempty divisions of a handwritten row.
// At each step start the next symbol or extend the previous symbol. Adjacent
// equal labels need no separator. Return posterior targets for backpropagation.
#include <cmath>
#include <algorithm>
#include <vector>
extern "C" double align8(int rows,int K,const int *n,const int *m,const int *labels,
    const int *roles,const float *p,const float *r,const float *priors,
    float warm,float *targets,float *layout){
    int offset=0,lab=0;
    double total=0;
    for(int b=0;b<rows;b++){
        const int N=n[b],M=m[b],W=M+1;
        std::vector<double> f((N+1)*W),back(W),next(W),step(N*W);
        f[0]=1;
        for(int i=0;i<N;i++){
            int a=offset+i;
            double stay=std::max<double>(p[a*K+K-1],1e-12)*std::exp(priors[a]*warm);
            step[i*W]=stay;
            double norm=0;
            for(int j=1;j<=std::min(M,i+1);j++){
                int t=lab+j-1;
                double hit=std::max<double>(p[a*K+labels[t]],1e-12);
                double role=std::max<double>(r[3*a+roles[t]],1e-8);
                step[i*W+j]=hit*std::sqrt(role);
                double value=f[i*W+j-1]*step[i*W+j]+f[i*W+j]*stay;
                if(M-j>N-i-1)value=0;
                f[(i+1)*W+j]=value;
                norm+=value;
            }
            norm=std::max(1e-100,norm);
            for(int j=1;j<=M;j++)f[(i+1)*W+j]/=norm;
            total-=std::log(norm);
        }
        back[M]=1;
        for(int i=N-1;i>=0;i--){
            int a=offset+i;
            double norm=0;
            for(int j=0;j<=M;j++){
                double value=(j>0?step[i*W]*back[j]:0);
                if(j<M)value+=step[i*W+j+1]*back[j+1];
                next[j]=value;
                norm+=value*f[i*W+j];
            }
            norm=std::max(1e-100,norm);
            for(int j=1;j<=M;j++){
                int t=lab+j-1;
                double mass=back[j]*f[i*W+j-1]*step[i*W+j]/norm;
                targets[a*K+labels[t]]+=mass;
                layout[3*a+roles[t]]+=mass;
                targets[a*K+K-1]+=back[j]*f[i*W+j]*step[i*W]/norm;
            }
            double z=*std::max_element(next.begin(),next.end());
            for(int j=0;j<=M;j++)back[j]=next[j]/std::max(1e-100,z);
        }
        lab+=M;offset+=N;
    }
    return total;
}
