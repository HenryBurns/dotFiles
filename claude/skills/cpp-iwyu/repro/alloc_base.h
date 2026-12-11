#pragma once
#include <cstddef>
#include <new>
#include "tune_alias.h"
namespace os {
template<typename T> struct max_size_of {};
template<typename T> struct alloc {
    using value_type = T;
    alloc() = default;
    template<typename U> alloc(alloc<U> const&) {}
    T* allocate(std::size_t n) { check(n); return static_cast<T*>(::operator new(n * sizeof(T))); }
    void deallocate(T* p, std::size_t) { ::operator delete(p); }
    void check(std::size_t) const { (void)tune_get<max_size_of<T>>(); }
    template<typename U> bool operator==(alloc<U> const&) const { return true; }
};
}
