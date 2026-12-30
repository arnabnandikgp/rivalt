import BankRegRead

namespace Program.BankRegScratch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open RegisterTree RegisterLookup OwnerScratch
variable {pid buf : Ptr}

theorem layoutRent (ok : Register.layout p pid s = .ok () t) : t.rent = s.rent := by
  change (Govern.record p pid 64 0xd6f0d82b7c842afb 6021 >>= fun _ => layoutKey p pid) s = _ at ok
  rw [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,record,look⟩ := ok
  obtain ⟨_,eqv⟩ := BankObserved.header record
  subst v
  exact BankSetupRent.checkedKey (t := t) (s := layoutArgs s p) (q := p) (pid := pid)
    (b := s.stackSp-96) (n := 3) (off := 64) look

theorem directoryRent (ok : Register.directory p pid s = .ok () t) : t.rent = s.rent := by
  have parts : Register.directory p pid =
      (Govern.record p pid 34 0x8c8c9b403a5a808b 6021 >>= fun _ =>
        requireWritable p >>= fun _ => directoryKey p pid) := by
    simp only [Register.directory,directoryKey,Register.directorySeeds,GovernRole.assoc]
  simp only [parts,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff] at ok
  obtain ⟨v,record,y,⟨_,eq⟩,look⟩ := ok
  obtain ⟨_,eqv⟩ := BankObserved.header record
  subst v
  subst y
  exact BankSetupRent.checkedKey (t := t) (s := directoryArgs s p) (q := p) (pid := pid)
    (b := s.stackSp-168) (n := 7) (off := 128) look

theorem prepared (pre : Below s t buf) (space : buf.toNat+168 ≤ s.stackSp.toNat)
    (mid side shard level path : Ptr) :
    Below s (RegisterTree.setup t buf mid side shard level path) buf := by
  have word := writeFour pre 164 0x72696472 (by change buf.toNat+164+4 ≤ _;omega)
  have first := writePair word 0 (buf+164) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have id := writePair first 16 mid 4 (by change buf.toNat+16+16 ≤ _;omega)
  have one := writePair id 32 side 1 (by change buf.toNat+32+16 ≤ _;omega)
  have group := writePair one 48 shard 2 (by change buf.toNat+48+16 ≤ _;omega)
  have depth := writePair group 64 level 1 (by change buf.toNat+64+16 ≤ _;omega)
  exact writePair depth 80 path 8 (by change buf.toNat+80+16 ≤ _;omega)

structure Area (s t : SvmState) (buf : Ptr) : Prop where
  keep : Below s t buf
  space : buf.toNat+168 ≤ s.stackSp.toNat
  rent : t.rent = s.rent

theorem rootArea (room : 184 ≤ s.stackSp.toNat) (x : Slots) :
    Area s ((root x).args s) ((root x).buf s) := by
  let b := s.stackSp-184
  have top : b.toNat+184 = s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by exact room),show (184:Ptr).toNat = 184 by rfl]
    omega
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have one := GovernLookup.writeByte start 168 10 (by change b.toNat+168+1 ≤ _;omega)
  have two := writeWord one 176 0 (by change b.toNat+176+8 ≤ _;omega)
  have fit : b.toNat+168 ≤ s.stackSp.toNat := by omega
  exact ⟨prepared two fit (AccountView.dataPtr x.src+42) (x.msg+8) (x.msg+9) (b+168) (b+176),fit,rfl⟩

theorem childArea (room : 168 ≤ s.stackSp.toNat) (x : Slots) :
    Area s ((RegisterChild.child x).args s) ((RegisterChild.child x).buf s) := by
  let b := s.stackSp-168
  let a := AccountView.dataPtr x.src
  have top : b.toNat+168 ≤ s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by exact room),show (168:Ptr).toNat = 168 by rfl]
    omega
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  exact ⟨prepared start top (a+10) (a+14) (a+15) (x.msg+8) (x.msg+9),top,rfl⟩

theorem pageArea (room : 160 ≤ s.stackSp.toNat) (x : Slots) :
    BankSetupSearch.Scratch s (RegisterPageRoute.args x s) := by
  let b := BankSetupSearch.base s
  let a := AccountView.dataPtr x.src
  have top : b.toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have word := writeFour start 145 0x6b636974 (by change b.toNat+145+4 ≤ _;omega)
  have first := writePair word 0 (b+145) 4 (by change b.toNat+0+16 ≤ _;omega)
  have id := writePair first 16 (a+10) 4 (by change b.toNat+16+16 ≤ _;omega)
  have one := writePair id 32 (a+14) 1 (by change b.toNat+32+16 ≤ _;omega)
  have group := writePair one 48 (a+15) 2 (by change b.toNat+48+16 ≤ _;omega)
  exact ⟨room,writePair group 64 (x.msg+8) 8 (by change b.toNat+64+16 ≤ _;omega),rfl⟩

theorem preserved (h : Area s t buf) (ok : RegisterNode.lookup t buf pid = .ok 0 u) :
    Below s u buf ∧ u.rent = s.rent := by
  have endAt := h.space
  have hi := s.stackSp.toNat_lt
  have out : (buf+128).toNat = buf.toNat + 128 :=
    u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have bump : (buf+160).toNat = buf.toNat + 160 :=
    u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  refine ⟨⟨(tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok).trans h.keep.sp,?_⟩,
    (BankSetupSearch.schedule ok).trans h.rent⟩
  intro j low
  exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (h.keep.keep j low)

end Program.BankRegScratch
