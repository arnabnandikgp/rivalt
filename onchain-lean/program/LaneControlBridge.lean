import LaneControlSend

namespace Program.LaneControlBridge
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}
open LaneControlAccess (request)
open LaneControlRule (target attempt)
open LaneControlDecision (Callee Last)
open LaneControlWire (payload)
open MakerManageRule (changed configured)
open LaneControlInner (allowed updated event)
open LaneControlPrefix (Staged preflight finish)
open LaneControlPacket (Packet roles)
open LaneControlTable (invoke views)
open CpiInvokeAuto
variable {seeds b : Ptr}
open LaneControlInner (execute Serialization)
open LaneControlSend (Prepared Book)
variable {a : LaneControlInner.Input} {inner : SvmState}

/-- The syscall dispatcher supplies the producer input and copies the
returned book data only. It never supplies an outer admission decision. -/
def Transfer (v : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (seeds : Ptr) (a : LaneControlInner.Input) : SvmStep Unit → Prop
  | .err _ _ => ∃ err t, send p xs seeds v = .err err t
  | .ok _ inner => ∃ u, send p xs seeds v = .ok () u ∧
      BankRegion.Only v u p xs Book ∧
      (row u p xs 6).data = (row inner a.origin a.slots 2).data

structure Runtime (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) : Prop where
  high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  deliver : ∀ seeds v b w, Prepared s v w p len xs seeds b →
    ∃ a, Serialization s p len xs e a ∧ Transfer v p xs seeds a (execute a)

def publication (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  {row s p xs 6 with data := (updated s p len xs).data}

structure Returned (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  keep : BankRetain.Preserved s u p xs len Book
  image : row u p xs 6 = publication s p len xs
  stack : u.stackSp.toNat+1168 = s.stackSp.toNat
  quiet : u.logs = s.logs
  calls : u.cpiTrace.length = s.cpiTrace.length+1

structure Event (a : LaneControlInner.Input) (inner : SvmState) (log : Bytes) : Prop where
  success : execute a = .ok () inner
  trace : traceOf inner = traceOf (OwnerTriple.logged a.state [log])

variable (ctx : LaneControlAccess.Context s p len xs e)
    (runtime : Runtime s p len xs e)
    (m : Prepared s v w p len xs seeds b)
include ctx m

theorem fromCall (hit : send p xs seeds v = .ok () u)
    (bookOnly : BankRegion.Only v u p xs Book)
    (updatedBytes : (row u p xs 6).data = (updated s p len xs).data) :
    Returned s u p len xs := by
  have fr := LaneControlSend.frame ctx m
  have initial := (LaneControlPrefix.staged ctx m.pre).2.frame
  rw [m.step] at hit
  obtain ⟨_,sp,logs,calls⟩ := LaneControlSend.call hit
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  have same : BankRegion.Only s u p xs Book := by
    intro j hi away
    have bound := initial.level
    exact (bookOnly j (by omega) away).trans (initial.keep j hi)
  refine ⟨BankRetain.preserve ctx.table same,?_,by rw [sp,fr.level],
    logs.trans tr.2.2.1,by rw [calls,tr.2.2.2.1]⟩
  exact congrArg (fun bs => {row s p xs 6 with data := bs}) updatedBytes

def Outcome (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) (seeds : Ptr) :=
  (allowed s p len xs e ∧
    ∃ a inner u, Serialization s p len xs e a ∧ Event a inner (event s p len xs) ∧
      send p xs seeds v = .ok () u ∧ Returned s u p len xs) ∨
  (¬ allowed s p len xs e ∧ ∃ a inner c err t, Serialization s p len xs e a ∧
    execute a = .err c inner ∧ traceOf inner = traceOf a.state ∧ send p xs seeds v = .err err t)

include runtime in
theorem producer : Outcome s v p len xs e seeds := by
  have who := (LaneControlPrefix.staged ctx m.pre).1
  obtain ⟨a,h,link⟩ := runtime.deliver _ _ _ _ m
  cases op : execute a with
  | ok x inner =>
    cases x
    rw [op,Transfer] at link
    obtain ⟨u,hit,keep,newBook⟩ := link
    obtain ⟨yes,written,log⟩ := LaneControlInner.returned h who op
    rw [written] at newBook
    exact .inl ⟨yes,a,inner,u,h,⟨op,log⟩,hit,fromCall ctx m hit keep newBook⟩
  | err c inner =>
    rw [op,Transfer] at link
    obtain ⟨err,t,refused⟩ := link
    obtain ⟨no,quiet,_⟩ := LaneControlInner.error h who op
    exact .inr ⟨no,a,inner,c,err,t,h,op,quiet,refused⟩

end Program.LaneControlBridge
