#pragma once
#include <vector>
#include "alloc_base.h"
namespace ptl { template<typename T> using vector = std::vector<T, os::alloc<T>>; }
