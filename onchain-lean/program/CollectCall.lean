import CollectTracked

namespace Program.CollectCall
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput

/-! The directory supplies the expected address. The actual runtime
response determines the key image, stack usage and write boundary. -/
variable {s t : SvmState} {buf n pid out bump ctx : Ptr} {k : Key}

theorem quiet (ok : tryFindProgramAddress buf n pid out bump s = .ok 0 t) :
    traceOf t = traceOf s := by
  unfold tryFindProgramAddress sysTryFindProgramAddress at ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  rename_i input _ _
  unfold tryFindPdaDecoded at ok
  dsimp only at ok
  cases ret : tryFindPda input (s.readBytes pid 32) with
  | none => rw [ret] at ok;cases ok
  | some pair =>
    obtain ⟨digest,b⟩ := pair
    rw [ret] at ok
    dsimp only [applyPdaResult] at ok
    split at ok
    · cases ok
    · cases ok
      exact OwnerEvents.bytes ..

theorem preserved (ok : tryFindProgramAddress buf n pid out bump s = .ok 0 t)
    (fit : out.toNat+32 ≤ 2^64) (j : Ptr)
    (lo : out.toNat+32 ≤ j.toNat) (hi : bump.toNat < j.toNat) : t.mem j = s.mem j := by
  apply WritesWithin.tryFindProgramAddress _ _ _ _ _ fit _ _ _ ok j
  unfold inSpan
  rw [show (32:Ptr).toNat = 32 by rfl,show (1:Ptr).toNat = 1 by rfl]
  omega

def target (s : SvmState) := s.stackSp - 40
def call (s : SvmState) (ctx buf n : Ptr) :=
  tryFindProgramAddress buf n ({ s with stackSp := target s }.readU64 ctx) (target s) (target s+32)
    { s with stackSp := target s }

theorem actual (ok : call s ctx buf n = .ok 0 t) :
    derive ctx buf n s = .ok (target s) t := by
  have alloc : stackAlloc 40 s = .ok (target s) {s with stackSp := target s} := rfl
  unfold call at ok
  simp only [derive,alloc,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,ok]
  rfl

theorem returned (room : 40 ≤ s.stackSp.toNat)
    (address : Address.result (call s ctx buf n) (target s) = some k) :
    ∃ t, derive ctx buf n s = .ok (target s) t ∧ AccountImage.KeyAt t (target s) k ∧
      Frame s t 40 := by
  obtain ⟨t,ok,key⟩ := (Address.returnedKey ..).mp address
  have depth : (target s).toNat+40 = s.stackSp.toNat := by
    rw [target,UInt64.toNat_sub_of_le s.stackSp 40 (UInt64.le_iff_toNat_le.mpr room),
      show (40:Ptr).toNat = 40 by rfl]
    omega
  have top := s.stackSp.toNat_lt
  have pos : (target s+32).toNat = (target s).toNat+32 :=
    u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have op := actual ok
  unfold call at ok
  have q := quiet ok
  refine ⟨t,op,key,?_,?_,q⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact depth
  · intro j ge
    exact preserved ok (by omega) j (by omega) (by omega)

end Program.CollectCall
