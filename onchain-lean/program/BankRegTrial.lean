import BankRegMark

namespace Program.BankRegTrial
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}
open BankRegBank BankSetupLedger
open CreateBank BankSetupMap
variable {post : SvmState} {i : Nat} {bs par : Bytes} {events : List Bytes}
variable {x : Slots} {plan : Plan} {code : Ptr}

/- Isolate the actual prefix through the System call and any provisional
header. The page path has to keep the bump for its later stores. -/
def node (x : Slots) (plan : Plan) : SolanaM UInt8 := do
  Create.fresh x.g x.dst x.sys
  plan.check
  fun t => (do
    Register.allocate x.g x.dst x.sys x.pid (plan.buf t)
    return (0 : UInt8) : SolanaM UInt8) (plan.args t)

def trial (x : Slots) : Kind → SolanaM UInt8
  | .root => node x (root x)
  | .child => node x (RegisterChild.child x)
  | .page => do
    Create.fresh x.g x.dst x.sys
    RegisterPageRoute.auth x
    let bs ← RegisterPageRoute.setup x
    Create.invoke x.g x.dst x.sys x.pid 4393 bs.1
    return bs.2

def finish (x : Slots) : Kind → UInt8 → SolanaM Unit
  | .root => fun _ => (root x).finish
  | .child => fun _ => (RegisterChild.child x).finish
  | .page => RegisterPage.finish x

theorem combine (x : Slots) (plan : Plan) (f : SolanaM Unit) :
    (node x plan >>= fun _ => f) =
    (do Create.fresh x.g x.dst x.sys
        plan.check
        fun t => (Register.allocate x.g x.dst x.sys x.pid (plan.buf t) >>= fun _ => f) (plan.args t)
      : SolanaM Unit) := by
  simp only [node,GovernRole.assoc]
  congr 1
  funext _
  congr 1
  funext _ t
  exact congrFun ((GovernRole.assoc (Register.allocate x.g x.dst x.sys x.pid (plan.buf t))
    (fun _ => pure (0:UInt8)) (fun _ => f)).trans (by simp only [CreateInvoke.pureBind])) _

theorem normal (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (kind : Kind) :
    body p xs len (selector kind) =
      (trial (slots p xs len) kind >>= finish (slots p xs len) kind) := by
  cases kind
  · exact (combine _ _ _).symm
  · exact (combine _ _ _).symm
  · simp only [selector,body,trial,finish,RegisterPageRoute.parts,GovernRole.assoc,CreateInvoke.pureBind]

def excess (x : Slots) (kind : Kind) (n : Ptr) :=
  RegisterWire.extra x.sys 2 (n-4) (match kind with | .root => false | _ => true)

theorem more (valid : ValidSerializedInput s p xs len) (large : 4 < xs.length) (kind : Kind) :
    step (selector kind) p (UInt64.ofNat xs.length) s =
      (trial (slots p xs len) kind >>= fun _ =>
        excess (slots p xs len) kind (UInt64.ofNat xs.length)) s := by
  have no : UInt64.ofNat xs.length ≠ 4 := by
    intro eq
    have a := congrArg UInt64.toNat eq
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt valid.lenLt64,show (4:Ptr).toNat = 4 by rfl] at a
    omega
  have parse := valid.parse4_valid (Nat.le_of_lt large)
  cases kind
  · rw [selector,step,RegisterWire.root,SetupDispatch.advance _ parse,trial,combine]
    simp only [beq_iff_eq,no,ite_false]
    rfl
  · rw [selector,step,RegisterWire.child,SetupDispatch.advance _ parse,trial,combine]
    simp only [beq_iff_eq,no,ite_false]
    rfl
  · rw [selector,step,RegisterWire.page,SetupDispatch.advance _ parse]
    simp only [beq_iff_eq,no,ite_false,Register.preparePage,trial,RegisterPageRoute.setup,
      GovernRole.assoc,CreateInvoke.pureBind]
    rfl

theorem stages (wire : BankObserved.Input s p xs len) (tag : Selector s p xs len (selector kind))
    (many : 4 ≤ xs.length) (wide : BankRegWire.width (selector kind) ≤ len.toNat) :
    RegisterWire.entry p s =
      (trial (slots p xs len) kind >>= fun b =>
        if xs.length = 4 then finish (slots p xs len) kind b
        else excess (slots p xs len) kind (UInt64.ofNat xs.length)) s := by
  have count : BankRegWire.count (selector kind) = 4 := by cases kind <;> rfl
  by_cases eq : xs.length = 4
  · rw [route wire tag ⟨eq.trans count.symm,wide⟩,normal]
    simp only [eq,ite_true]
  · rw [BankRegWire.decode wire tag,count,ite_eq_left many,ite_eq_left wide,more wire.wire (by omega)]
    simp only [ite_eq_right eq]

end Program.BankRegTrial
