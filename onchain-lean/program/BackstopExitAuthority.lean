import BackstopExitAddress

namespace Program.BackstopExitAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BackstopExitAddress
open GovernCheck (Spec before combine asSpec)
open GovernInput (Frame keyAfter compose)

def auth (q : Slots) := BackstopExit.authorize q.o q.m q.c q.pid

/-- Matching responses for reached address queries, including a failed derivation.
The transaction clock is queried only after both checks. -/
structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  margin : lookup s q.m q.o q.pid 0x6e696772616d 0 6 =
    rt.env.derive (seeds root f.owner.raw.account.key f.margin.raw)
  capacity : ∀ t, BackstopExit.address q.m q.o q.pid 0x6e696772616d 0 6 s = .ok () t →
    BackstopExit.margin q.o q.m t = .ok () t →
    lookup t q.c q.m q.pid 0x706f74736b636162 0x7061635f 12 =
      rt.env.derive (seeds cap f.margin.raw.account.key f.capacity.raw)

theorem checked (im : Images s q rt f) (head : header rt f)
    (service : Responses s q rt f) (room : 224 ≤ s.stackSp.toNat) :
    Spec s (auth q s) 224 (authentic rt f) := by
  unfold auth BackstopExit.authorize authentic
  rw [←service.margin]
  refine combine (b:=112) (derived im.margin.info.address (by omega)) ?_
  intro t rootCall first
  have ok := marginFields (b:=f.owner.raw) (keyAfter im.owner.info.address first)
    (MakerHeader.later im.margin first) head.2.1.2.1
  by_cases good : margin f.owner.raw f.margin.raw
  · rw [←service.capacity t rootCall ((ok _).mpr ⟨good,rfl⟩)]
    refine before ok ?_
    have level := first.level
    refine combine (b:=0) (derived (keyAfter im.capacity.info.address first) (by omega)) ?_
    intro u _ second
    exact asSpec (activeFields (b:=f.margin.raw)
      (keyAfter im.margin.info.address (compose first second))
      (MakerHeader.later im.capacity (compose first second)) head.2.2.2.1.2.1)
  · constructor
    · simp only [GovernProof.Success,bind_ok_iff,OwnerContext.one,ok,good,false_and,exists_const]
      grind
    · intro u success
      obtain ⟨⟨⟩,v,hm,_⟩ := (bind_ok_iff ..).mp success
      exact (good ((ok v).mp hm).1).elim

end Program.BackstopExitAuthority
