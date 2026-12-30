import MakerManage
import MakerInitRule
import MakerDynamic

namespace Program.MakerManageRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}

def selector : Bytes := [168,141,131,54,79,150,88,36]

/-- The controller lookup uses the clearing program's canonical derivation.
The book lookup instead uses the producer and stored bump. -/
def seeds (book : Raw) : List Bytes :=
  [[109,97,107,101,114,95,99,116,114,108],part book.data 106 32]

def authority (e : MakerRule.Env) (owner ctrl book : Raw) :=
  owner.signer && ctrl.signer && book.account.writable &&
    MakerRule.bound e book 619 MakerRule.bookTag (MakerRule.bookSeeds book) &&
    e.address (seeds book) == some ctrl.account.key && key book 10 == owner.account.key

def updater (e : MakerRule.Env) (msg : Bytes) :=
  if Wire.read msg 445 32 == 0 then Wire.read msg 477 8 == 0
  else decide (e.slot.toNat < Wire.read msg 477 8)

def valid (e : MakerRule.Env) (book : Raw) (msg : Bytes) :=
  word book 182 == UInt64.ofNat (Wire.read msg 8 8) && MakerShapeCheck.shape msg 16 &&
  updater e msg && (word book 182).toNat + 1 < 2^64

def epoch (book : Raw) := encode 8 ((word book 182).toNat+1)

def changed (book : Raw) (msg : Bytes) : Raw :=
  let payload := book.data.take 142 ++ part msg 445 40 ++ epoch book ++
    part msg 16 429 ++ book.data.drop 619
  {book with data := payload}

def configured (book : Raw) (msg : Bytes) : Bytes :=
  [45,163,86,209,202,148,119,12,1] ++ asBytes book.account.key ++ part book.data 42 96 ++
    part book.data 10 32 ++ epoch book ++ part msg 445 40 ++ part msg 16 429

def execute (e : MakerRule.Env) (msg : Bytes) : List Raw → Option (List Raw × List Bytes)
  | [owner,ctrl,book] =>
    if msg.take 8 == selector && 485 ≤ msg.length && authority e owner ctrl book &&
        valid e book msg then
      some ([owner,ctrl,changed book msg],[configured book msg])
    else none
  | _ => none

theorem decision :
    execute e msg [owner,ctrl,book] = some ([owner,ctrl,out],[event]) ↔
    msg.take 8 = selector ∧ 485 ≤ msg.length ∧ authority e owner ctrl book = true ∧
    valid e book msg = true ∧ out = changed book msg ∧ event = configured book msg := by
  unfold execute
  split <;> simp_all [and_assoc] <;> grind

theorem size (auth : authority e owner ctrl book) : 619 ≤ book.data.length := by
  simp only [authority,MakerRule.bound,Bool.and_eq_true,decide_eq_true_eq] at auth
  exact auth.1.1.2.1.1.1.2

theorem admitted (ok : valid e book msg) :
    word book 182 = UInt64.ofNat (Wire.read msg 8 8) ∧ MakerShape.Valid msg 16 ∧
    updater e msg = true ∧ (word book 182).toNat + 1 < 2^64 := by
  simpa only [valid,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,MakerShapeCheck.valid,
    and_assoc] using ok

end Program.MakerManageRule
