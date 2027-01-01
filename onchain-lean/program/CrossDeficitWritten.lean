import CrossDeficitSession

namespace Program.CrossDeficitWritten
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track step sequence session revision fits gate signal rewrite)
open CrossDeficitPublish (Published)
open CrossDeficitDecision (trace)
open OwnerTriple (logged)
variable {s t u : SvmState} {p ctx ma acct prev : Ptr} {a : Track}
    {ds : List SerializedAccSpec}

def tail (p : Ptr) (ds : List SerializedAccSpec) (i : Nat) := dataPtr (accPtr p ds (3+i))

def untouched (p : Ptr) (ds : List SerializedAccSpec) (rest : List Row) (a : Track)
    (q j : Ptr) :=
  ¬inSpanNat (q+99) (4+4*a.markets.length) j ∧
  ∀ i r, rest[i]? = some r → rewrite a r ≠ r → ¬inSpanNat (tail p ds i) 243 j

def projected (u : SvmState) (p : Ptr) (ds : List SerializedAccSpec)
    (rest : List Row) (a : Track) :=
  ∀ i r, rest[i]? = some r → BytesAt u (tail p ds i) (rewrite a r).raw.data

structure Buffers (s u : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx acct : Ptr)
    (b : Bundle) (rest : List Row) (a : Track) : Prop where
  buffer : CrossDeficitSession.Buffered s u (dataPtr acct) b a
  records : projected u p ds rest a
  ordered : ∀ i, i < rest.length → (dataPtr acct).toNat+103 ≤ (tail p ds i).toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    untouched p ds rest a (dataPtr acct) j → u.mem j = s.mem j
  below : ctx.toNat+256 ≤ s.stackSp.toNat

structure Staged (s u : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx acct : Ptr)
    (b : Bundle) (rest : List Row) (a : Track) : Prop extends Buffers s u p ds ctx acct b rest a where
  gates : traceOf u = traceOf (logged s (a.additions.map (gate b)))

structure Written (s t : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ma acct : Ptr)
    (b : Bundle) (rest : List Row) (xs : List Item) (a : Track) : Prop where
  margin : BytesAt t ma (revision b)
  account : BytesAt t (dataPtr acct) (session b a)
  records : projected t p ds rest a
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    untouched p ds rest a (dataPtr acct) j → ¬inSpanNat (ma+101) 8 j →
    ¬inSpanNat (dataPtr acct+90) 8 j → t.mem j = s.mem j
  events : traceOf t = traceOf (logged s (trace b xs a))

theorem written (old : Staged s u p ds ctx acct b rest a)
    (done : CrossDeficitClose.Inputs u ctx ma acct prev b rest xs a)
    (room : fits b a) (op : Published u t ctx ma (dataPtr acct) b xs a) :
    Written s t p ds ma acct b rest xs a := by
  obtain ⟨_,fields⟩ := done.report.image
  have front := done.report.above
  have apart := done.report.apart
  have top := done.report.top
  have mm : (ma+101).toNat = ma.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have ss : (dataPtr acct+90).toNat = (dataPtr acct).toNat+90 :=
    u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  refine ⟨CrossDeficitSerialized.margin op fields.margin fields.wide front fields.apart top,
    CrossDeficitSession.written old.buffer room op front apart,?_,?_,
    CrossDeficitReport.trans old.gates op.event⟩
  · intro i r atIndex
    have low := old.ordered i (List.getElem?_eq_some_iff.mp atIndex).choose
    exact FundEvent.move (old.records i r atIndex) (fun j ge _ =>
      op.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  · intro j ge away margin session
    exact (op.keep j (Nat.le_trans old.below ge) margin session).trans (old.keep j ge away)

end Program.CrossDeficitWritten
