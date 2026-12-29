import OwnerPairSpec

/-! Factor the three-account path of the program, including the four
canonical lengths and the direction byte of an isolated movement. -/
namespace Program.OwnerRoutes
open LeanSVM LeanSVM.Verify Program.Owner

def send (o ma other ix pid : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr other
  requireMargin o ma pid 6005
  requireMargin o other pid 6008
  requireKeyNe (AccountView.keyPtr ma) (AccountView.keyPtr other) 6008
  requireKeyEq (m + 10) (p + 10) 6008
  clear m
  let amount ← loadU64 ix 8
  move (m + 83) (p + 83) amount
  bump m 101
  bump p 101
  emit ma ma other amount 3

def retire (m p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 45) == 0) 6012
  let children ← loadU16 m 99
  SolanaM.require (children > 0) 6010
  storeU16 m 99 (children - 1)
  storeU8 p 44 1
  bump p 129
  bump m 101

def isolated (ma other ix : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr other
  clear m
  let amount ← loadU64 ix 8
  let into ← loadU8 ix 16
  check (into <= 1)
  if into == 1 then
    move (m + 83) (p + 45) amount
    bump m 101
    emit ma ma other amount 2
  else
    move (p + 45) (m + 83) amount
    bump m 101
    emit ma other ma amount 2

def child (ma other ix pid tag len : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr other
  requirePosition ma other pid
  movementArgs ix len tag
  clearLeg (p + 53)
  if tag == 0xaa4ea730f1878f3b then
    retire m p
    return ()
  check (len >= 17 && tag == 0xbbe8ba5283778020)
  isolated ma other ix

def select (o ma other ix pid tag len : Ptr) : SolanaM Unit := do
  if tag == 0x286f73997f1625a5 then
    check (len == 16)
    send o ma other ix pid
    return ()
  requireMargin o ma pid 6006
  if tag == 0x5a17523f48bfdf74 then
    check (len == 8)
    attach (AccountView.dataPtr ma) other pid
    return ()
  child ma other ix pid tag len

theorem entry {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s p xs len) (three : xs.length = 3)
    (owner : s.mem (accPtr p xs 0) = ABI.nonDupMarker)
    (signed : s.readU8 (accPtr p xs 0 + ABI.accIsSignerOffset) ≠ 0) (length : 8 ≤ len) :
    let ix := afterAccsPtr p xs + 8
    Owner.entry p s = select (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      ix (ix+len) (s.readU64 ix) len s := by
  have num : Input.numAccounts p s = .ok 3 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,three]
    rfl
  have parse := hv.parse3_valid (by omega)
  have unique := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨owner,rfl⟩
  have auth := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed,rfl⟩
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  simp only [select,send,child,retire,isolated,Owner.entry,GovernRole.assoc]
  simp only [Bind.bind,SolanaM.bind,num,
    show ((3 : UInt64) == 2) = false by decide,beq_self_eq_true,
    Bool.false_eq_true,ite_false,ok,parse,unique,auth,
    decide_eq_true length,loadU64,rawLoadU64,UInt64.add_zero]

end Program.OwnerRoutes
