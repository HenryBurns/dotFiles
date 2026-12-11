#include "myvec.h"
struct Mine { int x; };
int use() { ptl::vector<Mine> v; v.push_back({1}); return v[0].x; }
