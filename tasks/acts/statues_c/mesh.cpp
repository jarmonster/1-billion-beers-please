// Mesh work for sculpt.py: decimation that keeps colour borders, self-intersection count, a little preview renderer.
// clang++ -O2 -std=c++17 -shared -fPIC mesh.cpp -o mesh.dylib
#include <vector>
#include <queue>
#include <set>
#include <map>
#include <unordered_map>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <algorithm>
#include <cstring>
using namespace std;
struct V3 { double x, y, z; };
static V3 operator-(V3 a, V3 b) { return {a.x-b.x, a.y-b.y, a.z-b.z}; }
static V3 operator+(V3 a, V3 b) { return {a.x+b.x, a.y+b.y, a.z+b.z}; }
static V3 operator*(V3 a, double k) { return {a.x*k, a.y*k, a.z*k}; }
static double dot(V3 a, V3 b) { return a.x*b.x+a.y*b.y+a.z*b.z; }
static V3 cross(V3 a, V3 b) { return {a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x}; }
static double len(V3 a) { return sqrt(dot(a, a)); }
static bool segtri(V3 p, V3 q, V3 a, V3 b, V3 c, V3& at) { V3 d = q-p, e1 = b-a, e2 = c-a, h = cross(d, e2); double det = dot(e1, h); if (fabs(det) < 1e-12) return false;
	V3 s = p-a; double u = dot(s, h)/det; if (u < 1e-4 || u > 1-1e-4) return false; V3 k = cross(s, e1); double w = dot(d, k)/det; if (w < 1e-4 || u+w > 1-1e-4) return false;
	double t = dot(e2, k)/det; at = p + d*t; return t > 1e-4 && t < 1-1e-4; }
static bool through(const V3* a, const V3* b, V3& at) { for (int k=0;k<3;k++) if (segtri(a[k],a[(k+1)%3],b[0],b[1],b[2],at) || segtri(b[k],b[(k+1)%3],a[0],a[1],a[2],at)) return true; return false; }
struct Q { double a[10] = {0};
	void plane(V3 n, double d, double w) { double p[4] = {n.x,n.y,n.z,d}; int k = 0; for (int i=0;i<4;i++) for (int j=i;j<4;j++) a[k++] += w*p[i]*p[j]; }
	void add(const Q& o) { for (int i=0;i<10;i++) a[i] += o.a[i]; }
	double at(V3 p) const { return a[0]*p.x*p.x+2*a[1]*p.x*p.y+2*a[2]*p.x*p.z+2*a[3]*p.x+a[4]*p.y*p.y+2*a[5]*p.y*p.z+2*a[6]*p.y+a[7]*p.z*p.z+2*a[8]*p.z+a[9]; }
	bool best(V3& o) const {
		V3 r0{a[0],a[1],a[2]}, r1{a[1],a[4],a[5]}, r2{a[2],a[5],a[7]}; V3 c = cross(r1, r2); double det = dot(r0, c);
		double t = a[0]+a[4]+a[7]; if (fabs(det) < 1e-4*t*t*t) return false;
		V3 b{-a[3],-a[6],-a[8]}; V3 c1 = cross(r2, r0), c2 = cross(r0, r1);
		o = (c*b.x + c1*b.y + c2*b.z) * (1/det); return true; } };
struct E { double c; int a, b, sa, sb; V3 p; bool operator<(const E& o) const { return c > o.c; } };
extern "C" int decimate(double* vv, int nv, int* ff, int* lab, int nf, double* wt, int target, double border) {
	vector<V3> v(nv); for (int i=0;i<nv;i++) v[i] = {vv[3*i],vv[3*i+1],vv[3*i+2]};
	vector<vector<int>> vf(nv); vector<char> dead(nf, 0); vector<int> st(nv, 0); vector<Q> q(nv);
	map<pair<int,int>, vector<int>> ef;
	auto fn = [&](int f) { return cross(v[ff[3*f+1]]-v[ff[3*f]], v[ff[3*f+2]]-v[ff[3*f]]); };
	for (int f=0; f<nf; f++) { V3 n = fn(f); double l = len(n);
		for (int k=0;k<3;k++) { int a = ff[3*f+k], b = ff[3*f+(k+1)%3]; vf[a].push_back(f); ef[{min(a,b),max(a,b)}].push_back(f);
			if (l > 1e-12) { V3 u = n*(1/l); q[a].plane(u, -dot(u, v[a]), l*0.5*wt[a]); } } }
	for (auto& e : ef) if (e.second.size() != 2 || lab[e.second[0]] != lab[e.second[1]]) for (int f : e.second) {
		V3 n = fn(f), d = v[e.first.second]-v[e.first.first]; V3 u = cross(n, d); double l = len(u); if (l < 1e-12) continue; u = u*(1/l);
		for (int a : {e.first.first, e.first.second}) q[a].plane(u, -dot(u, v[a]), border*dot(d, d)*wt[a]); }
	auto onb = [&](int a) { int l = -1; for (int f : vf[a]) { if (dead[f]) continue; if (l < 0) l = lab[f]; else if (l != lab[f]) return true; } return false; };
	priority_queue<E> h;
	auto push = [&](int a, int b) { Q s = q[a]; s.add(q[b]); V3 p, m = (v[a]+v[b])*0.5; double L = len(v[a]-v[b]);
		if (!s.best(p) || len(p-m) > 1.5*L) { p = m; double c = s.at(m); for (V3 o : {v[a], v[b]}) if (s.at(o) < c) { c = s.at(o); p = o; } }
		h.push({max(0.0, s.at(p)) + 2e-4*L*L*L*L*(wt[a]+wt[b])*0.5, a, b, st[a], st[b], p}); };
	for (auto& e : ef) push(e.first.first, e.first.second);
	// no collapse may push a face through another one: faces by grid cell
	const double CELL = 4; unordered_map<long long, vector<int>> grid;
	auto cells = [&](const V3* p, auto fnc) { int lo[3], hi[3]; double c[3][3] = {{p[0].x,p[0].y,p[0].z},{p[1].x,p[1].y,p[1].z},{p[2].x,p[2].y,p[2].z}};
		for (int k=0;k<3;k++) { lo[k] = (int)floor(min({c[0][k],c[1][k],c[2][k]})/CELL); hi[k] = (int)floor(max({c[0][k],c[1][k],c[2][k]})/CELL); }
		for (int x=lo[0];x<=hi[0];x++) for (int y=lo[1];y<=hi[1];y++) for (int z=lo[2];z<=hi[2];z++) fnc(((x+500LL)*1000+(y+500))*1000+z+500); };
	auto reg = [&](int f) { V3 p[3]; for (int k=0;k<3;k++) p[k] = v[ff[3*f+k]]; cells(p, [&](long long c) { grid[c].push_back(f); }); };
	for (int f=0; f<nf; f++) reg(f);
	vector<int> seen(nf, 0); int stamp = 0;
	int alive = nf; vector<char> gone(nv, 0);
	for (int pass = 0; pass < 12 && alive > target; pass++) {
	double flat = pass == 0 ? 0.1 : pass < 3 ? 0.06 : pass < 6 ? 0.03 : 0.01;
	if (pass) { set<pair<int,int>> es; for (int f=0; f<nf; f++) if (!dead[f]) for (int k=0;k<3;k++) es.insert({min(ff[3*f+k],ff[3*f+(k+1)%3]), max(ff[3*f+k],ff[3*f+(k+1)%3])}); for (auto& e : es) push(e.first, e.second); }
	while (alive > target && !h.empty()) { E e = h.top(); h.pop(); int a = e.a, b = e.b;
		if (gone[a] || gone[b] || st[a] != e.sa || st[b] != e.sb) continue;
		vector<int> sh; set<int> na, nb; int ls[2] = {-1,-2};
		for (int f : vf[a]) if (!dead[f]) { bool has = false; for (int k=0;k<3;k++) { int c = ff[3*f+k]; if (c == b) has = true; else if (c != a) na.insert(c); } if (has) sh.push_back(f); }
		for (int f : vf[b]) if (!dead[f]) for (int k=0;k<3;k++) { int c = ff[3*f+k]; if (c != a && c != b) nb.insert(c); }
		int common = 0; for (int c : na) common += nb.count(c);
		if (common != (int)sh.size() || sh.size() != 2) continue;
		ls[0] = lab[sh[0]]; ls[1] = lab[sh[1]];
		if (ls[0] == ls[1] && onb(a) && onb(b)) continue;
		bool bad = false;
		for (int s : {a, b}) for (int f : vf[s]) { if (dead[f] || f == sh[0] || f == sh[1]) continue; V3 p[3], o[3];
			for (int k=0;k<3;k++) { int c = ff[3*f+k]; o[k] = v[c]; p[k] = (c == a || c == b) ? e.p : v[c]; }
			V3 n0 = cross(o[1]-o[0], o[2]-o[0]), n1 = cross(p[1]-p[0], p[2]-p[0]); double l0 = len(n0), l1 = len(n1);
			double m = max(len(p[1]-p[0]), max(len(p[2]-p[0]), len(p[2]-p[1])));
			double m0 = max(len(o[1]-o[0]), max(len(o[2]-o[0]), len(o[2]-o[1])));
			if ((m > 1.6 && l1 < flat*m*m && l1*m0*m0 < l0*m*m) || (l0 > 0.03*m0*m0 && dot(n0, n1) < 0.4*l0*l1)) { bad = true; break; } }
		if (!bad) for (int s : {a, b}) for (int f : vf[s]) { if (bad) break; if (dead[f] || f == sh[0] || f == sh[1]) continue; V3 p[3], at; stamp++;
			for (int k=0;k<3;k++) { int c = ff[3*f+k]; p[k] = (c == a || c == b) ? e.p : v[c]; }
			cells(p, [&](long long c) { if (bad) return; auto it = grid.find(c); if (it == grid.end()) return; for (int g : it->second) { if (seen[g] == stamp || dead[g]) continue; seen[g] = stamp; bool own = false; V3 q[3];
				for (int k=0;k<3;k++) { int d = ff[3*g+k]; if (d == a || d == b) own = true; q[k] = v[d]; } if (own) continue; if (through(p, q, at)) { bad = true; return; } } }); }
		if (bad) continue;
		v[a] = e.p; q[a].add(q[b]); wt[a] = max(wt[a], wt[b]); gone[b] = 1; st[a]++; for (int f : sh) { dead[f] = 1; alive--; }
		for (int f : vf[b]) if (!dead[f]) { for (int k=0;k<3;k++) if (ff[3*f+k] == b) ff[3*f+k] = a; vf[a].push_back(f); }
		vector<int> keep; for (int f : vf[a]) if (!dead[f]) keep.push_back(f); vf[a] = keep; for (int f : keep) reg(f);
		set<int> nn; for (int f : keep) for (int k=0;k<3;k++) if (ff[3*f+k] != a) nn.insert(ff[3*f+k]);
		for (int c : nn) push(a, c); } }
	int n = 0; for (int f=0; f<nf; f++) if (!dead[f]) { for (int k=0;k<3;k++) ff[3*n+k] = ff[3*f+k]; lab[n++] = lab[f]; }
	for (int i=0;i<nv;i++) { vv[3*i] = v[i].x; vv[3*i+1] = v[i].y; vv[3*i+2] = v[i].z; }
	return n; }
// pairs of triangles that go through each other; the first `room` places are written to out
extern "C" int crossings(double* vv, int* ff, int nf, double* out, int room) { int n = 0; auto P = [&](int f, int k) { int i = ff[3*f+k]; return V3{vv[3*i],vv[3*i+1],vv[3*i+2]}; };
	vector<array<double,6>> bb(nf); for (int f=0;f<nf;f++) { V3 a=P(f,0),b=P(f,1),c=P(f,2); bb[f] = {min({a.x,b.x,c.x}),min({a.y,b.y,c.y}),min({a.z,b.z,c.z}),max({a.x,b.x,c.x}),max({a.y,b.y,c.y}),max({a.z,b.z,c.z})}; }
	for (int f=0;f<nf;f++) for (int g=f+1;g<nf;g++) { if (bb[f][0]>bb[g][3]||bb[g][0]>bb[f][3]||bb[f][1]>bb[g][4]||bb[g][1]>bb[f][4]||bb[f][2]>bb[g][5]||bb[g][2]>bb[f][5]) continue;
		V3 at, p[3] = {P(f,0),P(f,1),P(f,2)}, q[3] = {P(g,0),P(g,1),P(g,2)}; bool hit = through(p, q, at);
		if (hit) { if (n < room) { out[3*n]=at.x; out[3*n+1]=at.y; out[3*n+2]=at.z; } n++; } }
	return n; }
// orthographic, corner normals, one colour per triangle; right / up / to the viewer
extern "C" void render(double* vv, double* nn, float* col, int nf, double* basis, double* mid, double scale, unsigned char* img, int W, int H) {
	vector<double> z(W*H, -1e9); V3 r{basis[0],basis[1],basis[2]}, u{basis[3],basis[4],basis[5]}, w{basis[6],basis[7],basis[8]}, c{mid[0],mid[1],mid[2]};
	V3 L1 = r*-0.45+u*0.6+w*0.66, L2 = r*0.8+u*0.3-w*0.5; L1 = L1*(1/len(L1)); L2 = L2*(1/len(L2));
	for (int f=0; f<nf; f++) { double X[3],Y[3],Z[3]; V3 N[3]; for (int k=0;k<3;k++) { V3 p{vv[9*f+3*k],vv[9*f+3*k+1],vv[9*f+3*k+2]}; p = p-c; X[k]=dot(p,r)*scale+W/2.0; Y[k]=H/2.0-dot(p,u)*scale; Z[k]=dot(p,w); N[k] = {nn[9*f+3*k],nn[9*f+3*k+1],nn[9*f+3*k+2]}; }
		double A = (X[1]-X[0])*(Y[2]-Y[0])-(X[2]-X[0])*(Y[1]-Y[0]); if (fabs(A) < 1e-9) continue; bool back = A > 0;
		int x0=max(0,(int)min({X[0],X[1],X[2]})), x1=min(W-1,(int)max({X[0],X[1],X[2]})+1), y0=max(0,(int)min({Y[0],Y[1],Y[2]})), y1=min(H-1,(int)max({Y[0],Y[1],Y[2]})+1);
		for (int y=y0;y<=y1;y++) for (int x=x0;x<=x1;x++) { double px=x+0.5, py=y+0.5; double b=((px-X[0])*(Y[2]-Y[0])-(X[2]-X[0])*(py-Y[0]))/A, d=((X[1]-X[0])*(py-Y[0])-(px-X[0])*(Y[1]-Y[0]))/A, a=1-b-d; if (a<0||b<0||d<0) continue;
			double q=a*Z[0]+b*Z[1]+d*Z[2]; if (q <= z[y*W+x]) continue; z[y*W+x]=q; V3 n = N[0]*a+N[1]*b+N[2]*d; n = n*(1/max(1e-9,len(n)));
			double s = 0.42 + 0.68*max(0.0,dot(n,L1)) + 0.22*max(0.0,dot(n,L2)); for (int k=0;k<3;k++) img[3*(y*W+x)+k] = back ? (k==1?255:0) : (unsigned char)min(255.0, 255*pow(min(1.0, pow((double)col[3*f+k],2.2)*s),1/2.2)); } } }
