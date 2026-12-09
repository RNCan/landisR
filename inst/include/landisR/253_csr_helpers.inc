namespace {
struct Cohort253 {
  int species;
  double age;
  double biomass;
};
struct State253 {
  int eco;
  std::vector<Cohort253> cohorts;
};
template<typename T> void bytes253(std::string &s, const T &x) {
  const char *p=reinterpret_cast<const char *>(&x);
  s.append(p,sizeof(T));
}
// The legacy R key is computed by landisR_state_key(), which first calls
// landisR_normalize_cohort_state(): remove zero-biomass rows and order
// by canonical species index and then increasing age.  IMPORTANT: these
// transformations apply to the KEY only for EXISTING CSR states.  The raw
// CSR cohort row order must stay unchanged when those states are reused,
// because the reference keeps it until bs52_states_list_to_csr_cpp().
std::string key253(const State253 &state, bool preserve_order) {
  std::vector<Cohort253> normalized;
  normalized.reserve(state.cohorts.size());
  for (const auto &c : state.cohorts) {
    if (c.biomass > 0.0) normalized.push_back(c);
  }
  if (!preserve_order) std::sort(normalized.begin(), normalized.end(),
    [](const Cohort253 &a,const Cohort253 &b) {
      if (a.species != b.species) return a.species < b.species;
      return a.age < b.age;
    });
  std::string key;
  key.reserve(sizeof(int)*2+normalized.size()*(sizeof(int)+2*sizeof(double)));
  bytes253(key,state.eco);
  int count=static_cast<int>(normalized.size());
  bytes253(key,count);
  for (const auto &c:normalized) {
    bytes253(key,c.species);
    bytes253(key,c.age);
    bytes253(key,c.biomass);
  }
  return key;
}
}

