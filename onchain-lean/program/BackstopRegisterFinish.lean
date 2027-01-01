import BackstopRegisterEvents

namespace Program.BackstopRegisterFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterSpace (Layout)
open BackstopRegisterReady (Ready Assets)
open BackstopRegisterPost (Effect)
open FundChunk (Chunk part)
open Creation (zeros)
open Governance (asBytes)
open MarketReservesFrame (Window)
open CollectLogLevel (Stable bind copy)
open BackstopRegisterWriters (Root Pos Cap)
open BackstopRegisterOutput (Output Writes)
open FundBuffer (Source)
open OwnerTriple (logged)
open BackstopRegisterOutput (save)
open BackstopRegisterEvents (emit)
open BackstopRegisterPost (reserve)
open BackstopRegisterWire (finish)
open GovernProof (Success)

theorem path : finish q k s = .ok () t ↔ ∃ u v,
    reserve q s = .ok () u ∧ save q k u = .ok () v ∧ emit q (s.readU64 (q.ix+12)) v = .ok () t := by
  have cut : finish q k s = (do
      BackstopRegister.reserve q.b q.src q.pos (s.readU64 (q.ix+12))
        (s.readU64 (q.ix+20)) (s.readU64 (q.ix+28)) (s.readU64 (q.ix+36))
      save q k
      emit q (s.readU64 (q.ix+12)) : SolanaM Unit) s := by
    simp only [finish,BackstopRegister.finish,save,emit,GovernRole.assoc]
    rfl
  rw [cut]
  simp only [bind_ok_iff,OwnerContext.one,reserve]
  constructor
  · rintro ⟨u,a,v,b,c⟩;exact ⟨u,v,a,b,c⟩
  · rintro ⟨u,v,a,b,c⟩;exact ⟨u,a,v,b,c⟩

variable (layout : Layout q f) (ready : Ready s q rt msg f) (head : header rt f)
    (wide : 44 ≤ msg.length) (room : 480 ≤ s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
include layout ready head wide

theorem required (op : finish q k s = .ok () t) : allowed msg f := by
  obtain ⟨u,_,step,_⟩ := path.mp op
  exact (BackstopRegisterPost.admitted (BackstopRegisterWriters.input layout ready wide head)).mp
    ⟨u,step⟩

include room aligned

theorem possible (ok : allowed msg f) (k : Bumps) :
    ∃ v, finish q k s = .ok () v ∧ Output s v q msg f k ∧
      traceOf v = traceOf (logged s (logs s.slot msg f k)) := by
  have start := BackstopRegisterWriters.input layout ready wide head
  obtain ⟨u,step⟩ := (BackstopRegisterPost.admitted start).mpr ok
  have post := BackstopRegisterPost.posted start step
  obtain ⟨v,write,out⟩ := BackstopRegisterOutput.written layout ready head wide post k
  obtain ⟨w,events,done,log⟩ := BackstopRegisterEvents.emitted layout ready head ok out room aligned
  rw [←(BackstopRegisterPost.words start).a,UInt64.ofNat_toNat] at events
  exact ⟨w,path.mpr ⟨u,v,step,write,events⟩,done,log⟩

theorem applied (op : finish q k s = .ok () t) :
    allowed msg f ∧ Output s t q msg f k ∧ traceOf t = traceOf (logged s (logs s.slot msg f k)) := by
  have ok := required layout ready head wide op
  obtain ⟨v,step,post,trace⟩ := possible layout ready head wide room aligned ok k
  rw [op] at step
  cases step
  exact ⟨ok,post,trace⟩

end Program.BackstopRegisterFinish
