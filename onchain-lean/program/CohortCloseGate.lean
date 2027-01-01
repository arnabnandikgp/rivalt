import CohortCloseAlias
import CohortCloseSelected
import CohortCloseLive
import CohortCloseDecision

namespace Program.CohortCloseGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}
open CohortCloseView (View)
open CohortCloseMarkers (Images)
open CohortCloseCreateRule (Permit Written issue)
open CohortCloseReceiverKeys (Keyed)
open CohortCloseSpace (Space)
open GovernInput (Frame)
open Governance (field)
variable {rb gb : UInt8}
open CohortClosePrepare (Prepared)
open StartInput (Input)
open BankWire (message)
open CohortCloseWire (init)
open CohortCloseSource (aliases)
open CohortCloseCreateRule (issue)
open CohortCloseTail (Tail)
open AdlPermitLive (Clock stamp)
open CohortCloseDecision (initialState afterRent)
open CohortCloseReceiverKeys (Kind)
variable {slot x : Ptr}

def verify (q : Slots) : SolanaM Ptr := do
  init q
  aliases q.first q.n
  CohortCloseSelected.operation q
  CohortCloseLive.run q

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle)
    (slot : Ptr) : Prop where
  depth : 928 ≤ s.stackSp.toNat
  domain : header rt b → CohortCloseParents.Service s q rt b
  system : header rt b → ∀ u, CohortCloseParents.run q s = .ok () u →
    CohortCloseCreateRule.Bank u q.posts rt msg b.posts
  keys : header rt b → ∀ u v, CohortCloseParents.run q s = .ok () u →
    issue q.posts u = .ok () v →
    CohortCloseReceiverKeys.Service v q rt b ∧ 720 ≤ v.stackSp.toNat
  clock : ∀ v, init q s = .ok () v → Clock v rt slot ∧ 40 < v.stackSp.toNat

structure Allowed (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row)
    (rb gb : UInt8) : Prop where
  initial : initialState rt msg b
  permit : Permit rt msg b.posts rb gb
  keys : Keyed rt b
  width : 84 ≤ msg.length
  low : 1 ≤ tail.length
  high : tail.length ≤ 3
  distinct : CohortCloseRule.distinct (b.list tail) = true
  layout : CohortCloseRule.layout msg b
  permitted : CohortCloseRule.permitted rt slot b

theorem permitted : (Allowed rt slot msg b tail rb gb ∧ Kind b) ↔
    initialState rt msg b ∧ Permit rt msg b.posts rb gb ∧ afterRent rt slot msg b tail := by
  rw [afterRent,CohortCloseReceiverKeys.eligible]
  constructor
  · rintro ⟨⟨a,p,k,w,lo,hi,d,l,v⟩,kind⟩
    exact ⟨a,p,⟨k,kind⟩,w,lo,hi,d,l,v⟩
  · rintro ⟨a,p,⟨k,kind⟩,w,lo,hi,d,l,v⟩
    exact ⟨⟨a,p,k,w,lo,hi,d,l,v⟩,kind⟩

structure Stage (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rt : Runtime)
    (slot : Ptr) (b : Bundle) (tail : List Row) (rb gb : UInt8) : Prop where
  allowed : Allowed rt slot (message s p xs len) b tail rb gb
  setup : ∃ u, Prepared s u (slots p len xs) rt (message s p xs len) b rb gb ∧ Frame u t 40
  stable : Tail s t p xs
  data : View t (slots p len xs) (message s p xs len) b

variable (wire : Input s p len xs rt (b.list tail))
include wire

theorem fixed (step : init (slots p len xs) s = .ok () t) :
    distinct (b.list []) = true := by
  rw [CohortClosePrepare.parts,bind_ok_iff,OwnerContext.one] at step
  obtain ⟨_,start,_⟩ := step
  rw [CohortClosePrepare.start,bind_ok_iff,OwnerContext.one] at start
  obtain ⟨_,read,_⟩ := start
  rw [CohortCloseHeader.read,bind_ok_iff,OwnerContext.one] at read
  obtain ⟨_,op,_⟩ := read
  exact CohortCloseInput.initial wire op

variable (svc : Service s (slots p len xs) rt (message s p xs len) b slot)
include svc

theorem bank (diff : distinct (b.list []) = true) :
    CohortClosePrepare.Bank s (slots p len xs) rt (message s p xs len) b := by
  have im := CohortCloseInput.images wire diff
  obtain ⟨above,ix,_⟩ := BankLayout.instruction wire.bank.wire wire.bank.low
  exact ⟨im,CohortCloseView.inputs im above ix,CohortCloseSpace.bounds wire diff,
    BankWire.length ..,svc.depth,svc.domain,svc.system,svc.keys⟩

omit svc in
theorem still (a : Tail s t p xs) (f : Frame t u 40) : Tail s u p xs := by
  have many := CohortCloseInput.count wire
  have first := wire.bank.wire.accPtr_toNat (k:=23) (by omega)
  have level := f.level
  have hi := a.low
  have bound := wire.bank.wire.aboveAccLo
  exact ⟨fun j lo => (f.keep j (by omega)).trans (a.keep _ lo),by omega⟩

theorem accepted (sel : selected (message s p xs len)) (op : verify (slots p len xs) s = .ok x t) :
    x = slot ∧ ∃ rb gb, Stage s t p len xs rt slot b tail rb gb := by
  simp only [verify,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,start,_,alias,_,request,now⟩ := op
  have initial := fixed wire start
  have h := bank wire svc initial
  obtain ⟨rb,gb,r⟩ := CohortClosePrepare.accepted h start
  have suffix := CohortCloseTail.preserved h.layout wire.bank.low r
  obtain ⟨lo,hi,diff,rfl⟩ := (CohortCloseAlias.complete wire suffix initial).mp alias
  obtain ⟨v,opened,_⟩ := r.ready
  obtain ⟨layout,rfl⟩ := (CohortCloseSelected.checked r.retained opened.header r.length).mp request
  obtain ⟨clock,room⟩ := svc.clock _ start
  obtain ⟨eq,fr,live⟩ := CohortCloseLive.accepted r.retained opened.header clock room now
  exact ⟨eq,rb,gb,⟨⟨sel,initial,opened.header,opened.parents⟩,opened.creation,r.receiver,r.length,
    lo,hi,diff,layout,live⟩,⟨_,r,fr⟩,still wire suffix fr,r.retained.later fr⟩

theorem possible (allowed : Allowed rt slot (message s p xs len) b tail rb gb) :
    ∃ t, verify (slots p len xs) s = .ok slot t ∧ Stage s t p len xs rt slot b tail rb gb := by
  obtain ⟨_,diff,hd,linked⟩ := allowed.initial
  have bank := bank wire svc diff
  obtain ⟨u,op,r⟩ := CohortClosePrepare.possible bank hd linked allowed.permit allowed.keys allowed.width
  have suffix := CohortCloseTail.preserved bank.layout wire.bank.low r
  have alias := (CohortCloseAlias.complete wire suffix diff).mpr
    ⟨allowed.low,allowed.high,allowed.distinct,rfl⟩
  have request := (CohortCloseSelected.checked r.retained hd r.length).mpr ⟨allowed.layout,rfl⟩
  obtain ⟨clock,room⟩ := svc.clock _ op
  obtain ⟨t,live⟩ := (CohortCloseLive.complete r.retained hd clock room).mpr allowed.permitted
  have fr := (CohortCloseLive.accepted r.retained hd clock room live).2.1
  refine ⟨t,?_,allowed,⟨_,r,fr⟩,still wire suffix fr,r.retained.later fr⟩
  simp only [verify,bind_ok_iff,OwnerContext.one]
  exact ⟨u,op,u,alias,u,request,live⟩

end Program.CohortCloseGate
