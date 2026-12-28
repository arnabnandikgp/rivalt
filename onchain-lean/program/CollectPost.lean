import CollectPool

namespace Program.CollectPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectPool

def post (p r : Ptr) : SolanaM Unit := do
  CollectPool.add p r
  CollectPool.check p r
  Owner.bump p 80

def principal (s : SvmState) (p r : Ptr) := value s (p+48) + value s (r+48)
def residual (s : SvmState) (p r : Ptr) := value s (p+64) + value s (r+64)

def Allowed (s : SvmState) (p r : Ptr) (seq : Ptr) :=
  principal s p r < 2^128 ∧ residual s p r < 2^128 ∧
  Transfer.next (s.readU64 (p+80)) = some seq

structure Posted (s t : SvmState) (p r seq : Ptr) : Prop where
  principal : value t (p+48) = CollectPost.principal s p r
  dust : value t (p+64) = residual s p r
  revision : t.readU64 (p+80) = seq
  keep : ∀ j : Ptr, j.toNat < p.toNat+48 ∨ p.toNat+88 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {p r seq : Ptr}

theorem result (h : Room p r) (addOk : CollectPool.add p r s = .ok () u)
    (out : Written s u p (principal s p r % 2^128) (residual s p r % 2^128)) :
    post p r s =
      if principal s p r < 2^128 ∧ residual s p r < 2^128 then
        match Transfer.next (s.readU64 (p+80)) with
        | none => .err 6010 u
        | some v => .ok () (u.writeU64 (p+80) v)
      else .err 6010 u := by
  have hi := h.endPool
  have z : (p+80).toNat = p.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have eq : u.readU64 (p+80) = s.readU64 (p+80) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => out.keep _ (by omega))
  have c := checked h out
  simp only [post,Bind.bind,SolanaM.bind,addOk,c,principal,residual]
  by_cases yes : value s (p+48) + value s (r+48) < 2^128 ∧ value s (p+64) + value s (r+64) < 2^128
  · rw [ite_eq_left yes]
    change Owner.bump p 80 u = _
    rw [OwnerProof.bumpStep,eq]
    exact (ite_eq_left yes).symm
  · rw [ite_eq_right yes]
    exact (ite_eq_right yes).symm

theorem written (h : Room p r) (ok : Allowed s p r seq)
    (out : Written s u p (principal s p r % 2^128) (residual s p r % 2^128)) :
    Posted s (u.writeU64 (p+80) seq) p r seq := by
  have hi := h.endPool
  have x : (p+48).toNat = p.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have y : (p+64).toNat = p.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have z : (p+80).toNat = p.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have keep (j : Ptr) (ex : j.toNat < p.toNat+80 ∨ p.toNat+88 ≤ j.toNat) :
      (u.writeU64 (p+80) seq).mem j = u.mem j :=
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have same (j : Ptr) (a : j.toNat+16 ≤ p.toNat+80) :
      value (u.writeU64 (p+80) seq) j = value u j :=
    WideMemory.unchanged (by unfold Fits;omega) (fun k _ lt => keep _ (by omega))
  exact ⟨(same _ (by omega)).trans (out.principal.trans (Nat.mod_eq_of_lt ok.1)),
    (same _ (by omega)).trans (out.dust.trans (Nat.mod_eq_of_lt ok.2.1)),
    SvmState.readU64_writeU64_same ..,fun j ex => (keep j (by omega)).trans (out.keep j (by omega)),
    out.level,out.quiet⟩

theorem accepted (h : Room p r) (ok : Allowed s p r seq) :
    ∃ t, post p r s = .ok () t ∧ Posted s t p r seq := by
  obtain ⟨u,run,out⟩ := CollectPool.write s h
  refine ⟨_,?_,written h ok out⟩
  rw [result h run out,ite_eq_left ⟨ok.1,ok.2.1⟩,ok.2.2]

theorem refused (h : Room p r) (no : ¬ ∃ seq, Allowed s p r seq) :
    ∃ u, post p r s = .err 6010 u ∧ traceOf u = traceOf s := by
  obtain ⟨u,run,out⟩ := CollectPool.write s h
  refine ⟨u,?_,out.quiet⟩
  rw [result h run out]
  split
  · rename_i fit
    cases e : Transfer.next (s.readU64 (p+80)) with
    | none => rfl
    | some v => exact False.elim (no ⟨v,fit.1,fit.2,e⟩)
  · rfl

end Program.CollectPost
