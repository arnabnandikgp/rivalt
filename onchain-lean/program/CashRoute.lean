import CashProjection
import LeanSVM.Verify.ConstructiveCpiFwd

namespace Program.CashRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded

def slots (i : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,
    accPtr i xs 5,accPtr i xs 6,accPtr i xs 7,accPtr i xs 8,
    OwnerPair.message i xs,OwnerPair.program i xs 16⟩

def portfolio (p : Slots) (n count : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr p.m
  let slots := (← loadU32 m 150).toUInt64
  SolanaM.require ((← loadU64 m (154 + slots * 96)) == 0) 6042
  if (← Cash.flat m slots) == 1 then
    SolanaM.require (count == 9) 6000
  else
    let ctx ← stackAlloc 1440
    storeU64 ctx 0 p.pid
    storeU64 ctx 8 p.d
    storeU64 ctx 16 (AccountView.keyPtr p.m)
    Collect.start ctx (← AccountView.nextCursor p.tok) (count-9)
    Collect.cross ctx m (AccountView.dataPtr p.l) n slots

def transfer (p : Slots) (n : Ptr) (w : Bool) :=
  if w then Cash.pay p.tok p.v p.mint p.w p.auth n (AccountView.dataPtr p.d)
  else Cash.issue p.tok p.w p.mint p.v p.o n 0 0

abbrev gate (p : Slots) := Cash.admit (AccountView.dataPtr p.m)
  (AccountView.dataPtr p.l) (AccountView.dataPtr p.v)

abbrev complete (p : Slots) :=
  CashTail.tail p.m (AccountView.dataPtr p.l) (AccountView.dataPtr p.v) p.w

def scalar (p : Slots) (n : Ptr) (w : Bool) : SolanaM Unit := do
  gate p n w
  let old ← loadU64 (AccountView.dataPtr p.v) 64
  transfer p n w
  checkTokens p
  complete p n old w

def execute (p : Slots) (n count : Ptr) (w : Bool) : SolanaM Unit := do
  inspect p
  if w then portfolio p n count else SolanaM.require (count == 9) 6000
  scalar p n w

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes} {w : Bool}
    (hv : ValidSerializedInput s i xs 16) (count : 9 ≤ xs.length ∧ xs.length ≤ 73)
    (req : CashDecoded.request ix w) (im : BytesAt s (OwnerPair.message i xs) ix) :
    Cash.entry i s = execute (slots i xs) (amount ix) (UInt64.ofNat xs.length) w s := by
  have num : LeanSVM.Input.numAccounts i s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,hv.numAccsEq]
  have bound : (decide (UInt64.ofNat xs.length ≥ 9) && decide (UInt64.ofNat xs.length ≤ 73)) = true := by
    rw [Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq]
    change (9:Ptr) ≤ _ ∧ _
    simp only [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega : xs.length < 2^64)]
    exact count
  have parse := ConstructiveCpiFwd.parse9_valid hv (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have n : s.readU64 (OwnerPair.message i xs+8) = amount ix := by
    rw [amount,← OwnerImage.read64 im 8 (by rw [req.1];decide),UInt64.ofNat_toNat];rfl
  let sel : Ptr := if w then 0x22a16d949c4612b7 else 0xb6f2e15289c623f2
  have head : s.readU64 (OwnerPair.message i xs) = sel := by
    apply (AccountImage.tagEq im (by rw [req.1];decide) _).mpr
    rw [req.2];unfold sel;cases w <;> decide
  have dir : (sel == 0x22a16d949c4612b7) = w := by unfold sel;cases w <;> decide
  have tagOk : (w || sel == 0xb6f2e15289c623f2) = true := by unfold sel;cases w <;> decide
  unfold OwnerPair.message at head n
  simp only [Cash.entry,Cash.accounts,Cash.move,beq_self_eq_true,ite_true,GovernRole.assoc]
  simp only [Bind.bind,SolanaM.bind,num,parse,ok,loadU64,rawLoadU64,
    bound,
    beq_self_eq_true,UInt64.add_zero,head,n,dir,tagOk]
  have branch (test : Prop) [Decidable test] (a b : SolanaM Unit) (k : Unit → SolanaM Unit) :
      ((if test then a else b) >>= k) = (if test then a >>= k else b >>= k) := by
    by_cases h : test <;> simp [h]
  cases w <;> simp only [execute,portfolio,branch,inspect,signer,scalar,checkTokens,complete,CashTail.tail,
    CashFields.movement,CashPlan.delta,CashPlan.expected,transfer,Bool.false_eq_true,ite_false,
    ite_true,GovernRole.assoc] <;> rfl

end Program.CashRoute
