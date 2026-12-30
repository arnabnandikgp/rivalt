import ActivateAdmission

namespace Program.ActivateRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ActivateAdmission

/-! Walk exactly the fourteen account cursors in the source. A
successful parse rules out a short or extended list and duplicates
in the four counter slots before it reaches the financial guards. -/

def slots (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs 5,
    accPtr i xs 6,accPtr i xs 7,accPtr i xs 8,accPtr i xs 9,accPtr i xs 10,accPtr i xs 11,
    accPtr i xs 12,accPtr i xs 13,OwnerPair.message i xs,OwnerPair.program i xs len⟩

def execute (x : Slots) : SolanaM Unit := do
  ActivateAdmission.check x
  Activate.transition (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) (← loadU64 x.msg 8)

def markers (x : Slots) : SolanaM Unit := do
  requireNonDup x.c0 6008
  requireNonDup x.c1 6008
  requireNonDup x.c2 6008
  requireNonDup x.c3 6008

def Unique (s : SvmState) (x : Slots) :=
  s.mem x.c0 = ABI.nonDupMarker ∧ s.mem x.c1 = ABI.nonDupMarker ∧
    s.mem x.c2 = ABI.nonDupMarker ∧ s.mem x.c3 = ABI.nonDupMarker

theorem unique (x : Slots) (s t : SvmState) : markers x s = .ok () t ↔ Unique s x ∧ t = s := by
  simp only [markers,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,Unique]
  grind

def tailRun (x : Slots) (n next : Ptr) : SolanaM Unit := do
  if n > 14 then
    requireNonDup next 6008
    SolanaM.fail 6028
  let ix ← Input.instructionDataAt next
  let pid ← Input.programIdAt next
  Owner.check (ix.len >= 16)
  Owner.check ((← loadU64 ix.ptr 0) == 0x1882e47b7b8cc2aa)
  execute {x with pid := pid, msg := ix.ptr}

variable {s post : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}

theorem count (hv : ValidSerializedInput s i xs len) :
    Input.numAccounts i s = .ok (UInt64.ofNat xs.length) s := by
  simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq]

theorem walked (hv : ValidSerializedInput s i xs len) (size : 14 ≤ xs.length) :
    Activate.entry i s = (markers (slots i xs len) >>= fun _ =>
      tailRun (slots i xs len) (UInt64.ofNat xs.length) (accPtr i xs 14)) s := by
  have zero : accPtr i xs 0 = Input.firstAccount i := by
    unfold accPtr Input.firstAccount
    have : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [this];exact u64_add_0 _
  have n : UInt64.ofNat xs.length ≥ 14 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt hv.lenLt64]
    exact size
  have ok : SolanaM.require true 6013 s = .ok () s := rfl
  have n0 : AccountView.nextCursor (accPtr i xs 0) s = .ok (accPtr i xs 1) s :=
    hv.nextCursor_at (by omega)
  have n1 : AccountView.nextCursor (accPtr i xs 1) s = .ok (accPtr i xs 2) s :=
    hv.nextCursor_at (by omega)
  have n2 : AccountView.nextCursor (accPtr i xs 2) s = .ok (accPtr i xs 3) s :=
    hv.nextCursor_at (by omega)
  have n3 : AccountView.nextCursor (accPtr i xs 3) s = .ok (accPtr i xs 4) s :=
    hv.nextCursor_at (by omega)
  have n4 : AccountView.nextCursor (accPtr i xs 4) s = .ok (accPtr i xs 5) s :=
    hv.nextCursor_at (by omega)
  have n5 : AccountView.nextCursor (accPtr i xs 5) s = .ok (accPtr i xs 6) s :=
    hv.nextCursor_at (by omega)
  have n6 : AccountView.nextCursor (accPtr i xs 6) s = .ok (accPtr i xs 7) s :=
    hv.nextCursor_at (by omega)
  have n7 : AccountView.nextCursor (accPtr i xs 7) s = .ok (accPtr i xs 8) s :=
    hv.nextCursor_at (by omega)
  have n8 : AccountView.nextCursor (accPtr i xs 8) s = .ok (accPtr i xs 9) s :=
    hv.nextCursor_at (by omega)
  have n9 : AccountView.nextCursor (accPtr i xs 9) s = .ok (accPtr i xs 10) s :=
    hv.nextCursor_at (by omega)
  have n10 : AccountView.nextCursor (accPtr i xs 10) s = .ok (accPtr i xs 11) s :=
    hv.nextCursor_at (by omega)
  have n11 : AccountView.nextCursor (accPtr i xs 11) s = .ok (accPtr i xs 12) s :=
    hv.nextCursor_at (by omega)
  have n12 : AccountView.nextCursor (accPtr i xs 12) s = .ok (accPtr i xs 13) s :=
    hv.nextCursor_at (by omega)
  have n13 : AccountView.nextCursor (accPtr i xs 13) s = .ok (accPtr i xs 14) s :=
    hv.nextCursor_at (by omega)
  simp only [markers,tailRun,execute,ActivateAdmission.check,authorize,admin,ObserveAccess.authorize,
    assets,layout,ActivateReserves.check,counters,ActivateCounters.check,GovernRole.assoc]
  simp only [Activate.entry,Bind.bind,SolanaM.bind,count hv,n,decide_true,ok,← zero,
    n0,n1,n2,n3,n4,n5,n6,n7,n8,n9,n10,n11,n12,n13]
  rfl

theorem shape (hv : ValidSerializedInput s i xs len) (ok : Activate.entry i s = .ok () post) :
    xs.length = 14 ∧ Unique s (slots i xs len) := by
  have val : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt hv.lenLt64]
  by_cases size : 14 ≤ xs.length
  · rw [walked hv size,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨t,front,last⟩ := ok
    obtain ⟨clean,eq⟩ := (unique _ _ _).mp front
    refine ⟨?_,clean⟩
    apply Classical.byContradiction
    intro extra
    have big : UInt64.ofNat xs.length > 14 := by
      rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,val,show (14:Ptr).toNat = 14 by rfl];omega
    simp only [tailRun,big,ite_true,bind_ok_iff,OwnerContext.one,SolanaM.fail] at last
    obtain ⟨_,_,_,_,bad,_⟩ := last
    contradiction
  · have short : ¬ UInt64.ofNat xs.length ≥ 14 := by
      rw [ge_iff_le,UInt64.le_iff_toNat_le,val,show (14:Ptr).toNat = 14 by rfl];exact size
    simp only [Activate.entry,Bind.bind,SolanaM.bind,count hv,SolanaM.require,short,
      decide_false,Bool.false_eq_true,ite_false,SolanaM.fail] at ok
    contradiction

abbrev tag : Bytes := [170,194,140,123,123,228,130,24]

theorem route {ix : Bytes} (hv : ValidSerializedInput s i xs len) (wide : 16 ≤ len) (size : xs.length = 14)
    (im : BytesAt s (OwnerPair.message i xs) ix) (sz : 16 ≤ ix.length) (head : ix.take 8 = tag) :
    Activate.entry i s = .ok () post ↔ Unique s (slots i xs len) ∧ execute (slots i xs len) s = .ok () post := by
  have eq : accPtr i xs 14 = afterAccsPtr i xs := by rw [afterAccsPtr,size]
  have valid : s.readU64 (afterAccsPtr i xs+8) = 0x1882e47b7b8cc2aa :=
    (AccountImage.tagEq im (by omega) _).mpr head
  have op : Owner.check true s = .ok () s := rfl
  have tail : tailRun (slots i xs len) (UInt64.ofNat xs.length) (accPtr i xs 14) s =
      execute (slots i xs len) s := by
    simp only [tailRun,size,eq,show ¬ UInt64.ofNat 14 > 14 by decide,ite_false,
      Bind.bind,SolanaM.bind,Input.instructionDataAt,Input.programIdAt,rawLoadU64,
      Pure.pure,SolanaM.pure,hv.ixLenEq,decide_eq_true wide,beq_self_eq_true,op,loadU64,UInt64.add_zero,valid]
    rfl
  rw [walked hv (by omega),bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,front,last⟩
    obtain ⟨good,st⟩ := (unique _ _ _).mp front
    subst t
    exact ⟨good,tail ▸ last⟩
  · rintro ⟨good,last⟩
    exact ⟨s,(unique _ _ _).mpr ⟨good,rfl⟩,tail.symm ▸ last⟩

end Program.ActivateRoute
