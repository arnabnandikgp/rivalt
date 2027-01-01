import CancelIsolatedRead
import PlacementPositionRule

namespace Program.CancelIsolatedCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open GovernInput (Image Frame after)
open CancelIsolatedRead (Header Identity Orders)
open CollectSequence (bind refused)
open Governance (field asBytes)
variable {s t u : SvmState} {a m r l pid : Ptr} {ma ip rec listing : Raw} {e : Governance.Env}

/-- Account information at the point of the read. No assumption that
the selected witness has the expected header or financial fields. -/
structure Input (s : SvmState) (a m r l pid : Ptr) (e : Governance.Env)
    (ma ip rec listing : Raw) : Prop where
  position : LaneEndWitnessHeader.View s a ip
  margin : Address.Stored s m ma.account.key
  record : Image s r rec
  market : Image s l listing
  program : Address.Stored s pid e.runtime.clearing
  recordSize : rec.data.length = 124
  marketSize : listing.data.length = 83
  room : 112 ≤ s.stackSp.toNat

def seeds (ma ip listing : Raw) :=
  [[105,115,111],asBytes ma.account.key,field listing 42 4,field ip 42 2]

def Named (e : Governance.Env) (ma ip listing : Raw) :=
  (e.derive (seeds ma ip listing)).map Prod.fst = some ip.account.key

def Valid (e : Governance.Env) (ma ip rec listing : Raw) :=
  Header ip e.runtime.clearing ∧ Identity ip ma.account.key listing ∧
    Named e ma ip listing ∧ Orders ip rec

/-- Require service correspondence only when the preceding checks
reach the PDA call. The stored bump byte is not an input to the search. -/
def Service (s : SvmState) (a m pid : Ptr) (e : Governance.Env) (ma ip listing : Raw) :=
  Header ip e.runtime.clearing → Identity ip ma.account.key listing →
    PlacementPositionFind.address s pid m (dataPtr a) =
      (e.derive (PlacementPositionFind.seeds ma ip)).map Prod.fst

theorem seedBytes (size : ip.data.length = 157) (len : listing.data.length = 83)
    (link : Identity ip ma.account.key listing) :
    PlacementPositionFind.seeds ma ip = seeds ma ip listing := by
  have eq : decode (field ip 53 4) = decode (field listing 42 4) := link.2.2.2
  have x := (Output.recover (field ip 53 4)).2
  have y := (Output.recover (field listing 42 4)).2
  rw [show (field ip 53 4).length = 4 by simp [field,size],eq] at x
  rw [show (field listing 42 4).length = 4 by simp [field,len]] at y
  rw [PlacementPositionFind.seeds,x.symm.trans y,seeds]

variable (h : Input s a m r l pid e ma ip rec listing)
include h

theorem checked (svc : Service s a m pid e ma ip listing) :
    GovernCheck.Spec s (CancelIsolated.check a m (dataPtr r) (dataPtr l) pid s) 112
      (Valid e ma ip rec listing) := by
  rw [CancelIsolated.check]
  by_cases valid : Header ip e.runtime.clearing
  · have size : ip.data.length = 157 := valid.2.1.2.1
    have pos := h.position.image
    have data : BytesAt s (dataPtr a) ip.data := pos.bytes
    have pass := (CancelIsolatedRead.header h.position h.program).mpr ⟨valid,rfl,rfl⟩
    have same := CancelIsolatedRead.identity h.margin.bytes.data data size h.market.bytes h.marketSize
    rw [bind pass]
    by_cases link : Identity ip ma.account.key listing
    · rw [ite_eq_left link] at same
      rw [bind same]
      have derived := PlacementPositionFind.checked (pid:=pid) (m:=m) (a:=dataPtr a)
        h.room pos.info.address
      rw [svc valid link,seedBytes size h.marketSize link] at derived
      have old (v : SvmState) (frame : Frame s v 112) :
          CancelIsolated.orders (dataPtr r) (dataPtr a) v =
            if Orders ip rec then .ok () v else .err 6023 v :=
        CancelIsolatedRead.orders (MakerHeader.later pos frame).bytes size
          (after h.record frame).bytes h.recordSize
      constructor
      · constructor
        · rintro ⟨v,op⟩
          obtain ⟨⟨⟩,w,first,next⟩ := (bind_ok_iff ..).mp op
          rw [old w (derived.frame _ first)] at next
          split at next
          · exact ⟨valid,link,derived.iff.mp ⟨w,first⟩,by assumption⟩
          · cases next
        · rintro ⟨_,_,named,orders⟩
          obtain ⟨w,op⟩ := derived.iff.mpr named
          exact ⟨w,by rw [bind op,old w (derived.frame _ op),ite_eq_left orders]⟩
      · intro v op
        obtain ⟨⟨⟩,w,first,next⟩ := (bind_ok_iff ..).mp op
        rw [old w (derived.frame _ first)] at next
        split at next
        · cases next
          exact derived.frame _ first
        · cases next
    · rw [ite_eq_right link] at same
      rw [refused same]
      exact ⟨by simp [GovernProof.Success,Valid,link],fun _ op => by cases op⟩
  · rw [refused (CancelIsolatedRead.denied h.position h.program valid)]
    exact ⟨by simp [GovernProof.Success,Valid,valid],fun _ op => by cases op⟩

end Program.CancelIsolatedCheck
