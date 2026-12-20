#include <cstdlib>
void* operator new(size_t n){void* p=malloc(n?n:1);if(!p)abort();return p;}
void operator delete(void* p) noexcept {free(p);}
void operator delete(void* p,size_t) noexcept {free(p);}
namespace std { inline namespace __1 { void __libcpp_verbose_abort(const char*,...){abort();} }}
