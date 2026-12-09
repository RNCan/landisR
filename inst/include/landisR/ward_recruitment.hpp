#pragma once
// Shared deterministic Ward geometry and ordered directional traversal.
// No RNG ownership: caller provides draw, acceptance and source lookup.
// Keep historical probability arithmetic, cutoff, gates and neighborhood order
// in each model. Do not test active/mature before the draw.
#include <array>
#include <utility>
namespace landis_recruitment {
using Offset = std::pair<int,int>;
inline std::array<Offset,4> ward_offsets(int r, int c) {
  return {{{r,c},{c==0?0:-r,c==0?r:c},{-r,-c},{c==0?0:r,c==0?-r:-c}}};
}
template<class Draw,class Accept,class Source>
inline bool visit_ward_group(const std::array<Offset,4>& offsets,
                             Draw draw, Accept accept, Source source) {
  for (const auto& q : offsets) {
    const double u = draw();
    if (accept(u) && source(q)) return true;
  }
  return false;
}
// Eligibility only. Zero probability signals may still consume a draw in
// historical models; do not filter those here.
template<class Age> inline bool sprout_age(Age age, Age lo, Age hi) {
  return age >= lo && age <= hi;
}
}
