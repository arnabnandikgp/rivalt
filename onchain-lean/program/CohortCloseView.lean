import CohortCloseHeader
import FlatDefaultPrepare

namespace Program.CohortCloseView
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseMarkers (Images)
open FlatDefaultData (Data Width)
open JournalOpenSpace (Parent)

/-- The fee and evidence components of the common view are unused.
The extra evidence-width premise for its address lemmas is supplied
by the risk row, which already has 243 bytes. -/
def rowsOf (b : Bundle) : FlatDefaultRule.Bundle := {b.cash with e := b.risk}
def ptrs (q : Slots) : FlatDefaultWire.Slots := {q.cash with e := q.risk}

theorem width (hd : header rt b) : Width (rowsOf b) := by
  obtain ⟨_,⟨d,m,i,_⟩,⟨_,_,_,mint,v,w⟩,⟨l,_,pool,_,j,_⟩,⟨st,risk,_⟩,⟨ma,_,ip,ly,ex,_⟩⟩ := hd
  exact ⟨d.2.2.1,m.2.2.1,st.2.2.1,risk.2.2.1,ma.2.2.1,ip.2.2.1,ly.2.2.1,ex.2.2.1,
    i.2.2.1,Nat.le_of_eq mint.symm,Nat.le_of_eq v.2.2.1.symm,l.2.2.1,Nat.le_of_eq w.2.2.1.symm,
    pool.2.2.1,j.2.2.1,Nat.le_trans (by decide : 198 ≤ 243) risk.2.2.1⟩

structure View (s : SvmState) (q : Slots) (msg : Bytes) (b : Bundle) : Prop where
  data : Data s (ptrs q) msg (rowsOf b)
  capacity : Parent s q.c b.c

theorem inputs (im : CohortCloseMarkers.Images s q rt b) (above : s.stackSp.toNat ≤ q.ix.toNat)
    (message : BytesAt s q.ix msg) : View s q msg b := by
  have full : FlatDefaultInput.Images s (ptrs q) rt (rowsOf b) :=
    ⟨im.low,im.program,im.d,im.m,im.st,im.risk,im.ma,im.ip,im.ly,im.ex,im.i,im.mint,im.a,im.v,
      im.l,im.x,im.w,im.pool,im.j,im.risk,im.tok⟩
  exact ⟨FlatDefaultData.inputs full above message,
    ⟨im.c.info.address,im.c.data,Nat.le_trans im.low im.c.high⟩⟩

theorem View.later {n : Nat} (h : View s q msg b) (fr : GovernInput.Frame s t n) : View t q msg b :=
  ⟨h.data.later fr,h.capacity.later fr⟩

end Program.CohortCloseView
