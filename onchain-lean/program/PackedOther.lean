import PackedFind

namespace Program.PackedOther
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (live)
open AccountView (keyPtr dataPtr ownerPtr)
open AccountImage (asByte asKey keyEq)
variable {s t : SvmState} {m pos pid : Ptr} {a b c : Row} {rt : StartRule.Runtime} {len : Ptr}
    {r : Ptr} {n : UInt8} {page : Raw}

def base (r pid : Ptr) : SolanaM Unit := do
  requireNonDup r 6004
  requireKeyEq (ownerPtr r) pid 6004
  SolanaM.require (!(← AccountView.isExecutable r) && (← AccountView.dataLen r) == 6349) 6004

def check (r m pos : Ptr) (n : UInt8) : SolanaM Unit := do
  let a := dataPtr r
  SolanaM.require ((← loadU64 a 0) == 0xcb1bdbbd451a106e) 6004
  let i ← loadU8 a 106
  SolanaM.require ((← loadU8 a 8) == 1 && i < 2 && i != n) 6025
  requireKeyEq (a+10) (keyPtr m) 6025
  requireKeyEq (a+42) (keyPtr pos) 6025

abbrev owned (rt : StartRule.Runtime) (page : Raw) :=
  page.account.program = rt.env.program ∧ page.executable = false ∧ page.data.length = 6349

abbrev belongs (page : Raw) (b c : Row) (n : UInt8) :=
  page.data.take 8 = [110,16,26,69,189,219,27,203] ∧ byte page 8 = 1 ∧
    byte page 106 < 2 ∧ byte page 106 ≠ n ∧ key page 10 = b.raw.account.key ∧
    key page 42 = c.raw.account.key

theorem parts : PackedStart.sibling r m pos pid n = (do
    base r pid
    check r m pos n
    PackedFind.lookup r pid
    PackedDecoded.check (dataPtr r) (dataPtr pos) : SolanaM Unit) := by
  simp only [PackedStart.sibling,base,check,PackedFind.lookup,PackedDecoded.check,GovernRole.assoc]

theorem shape (id : Address.Stored s pid rt.env.program)
    (im : BankSlot.Slot s r page len) (fit : page.data.length < 2^64) :
    base r pid s = .ok () t ↔ owned rt page ∧ t = s := by
  have width : page.data.length = (UInt64.ofNat page.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have sz : UInt64.ofNat page.data.length = 6349 ↔ page.data.length = 6349 := by
    rw [← UInt64.toNat_inj,← width];rfl
  have off : s.mem (r+ABI.accIsExecutableOffset) = 0 ↔ page.executable = false := by
    have live : s.mem (r+ABI.accIsExecutableOffset) ≠ 0 ↔ page.executable = true := im.executable
    simpa using not_congr live
  simp [base,owned,AccountView.isExecutable,AccountView.dataLen,bind_ok_iff,
    OwnerContext.one,requireNonDup_ok_iff,requireKeyEq_ok_iff,require_ok_iff,
    im.info.marker,keyEq im.info.program.bytes.data id.bytes.data,
    OwnerAdmission.readLength im.info _ width,off,sz,and_assoc]

theorem fields (ma : Address.Stored s (keyPtr m) b.raw.account.key)
    (ip : Address.Stored s (keyPtr pos) c.raw.account.key)
    (bytes : BytesAt s (dataPtr r) page.data) (size : page.data.length = 6349) :
    check r m pos n s = .ok () t ↔ belongs page b c n ∧ t = s := by
  have mm := keyEq (asKey bytes 10 (by omega)) ma.bytes.data
  have ii := keyEq (asKey bytes 42 (by omega)) ip.bytes.data
  have ver : s.mem (dataPtr r+8) = byte page 8 := asByte bytes 8 (by omega)
  have num : s.mem (dataPtr r+106) = byte page 106 := asByte bytes 106 (by omega)
  have tag : s.readU64 (dataPtr r) = 0xcb1bdbbd451a106e ↔
      page.data.take 8 = [110,16,26,69,189,219,27,203] :=
    AccountImage.tagEq bytes (by omega) 0xcb1bdbbd451a106e
  simp [check,belongs,bind_ok_iff,OwnerContext.one,require_ok_iff,
    requireKeyEq_ok_iff,loadU64_ok_iff,loadU8_ok_iff,ver,num,tag,and_assoc]
  intro _ _ _ _
  constructor
  · rintro ⟨hm,rfl,hi⟩
    exact ⟨mm.mp hm,ii.mp hi,rfl⟩
  · rintro ⟨hm,hi,rfl⟩
    exact ⟨mm.mpr hm,rfl,ii.mpr hi⟩

end Program.PackedOther
