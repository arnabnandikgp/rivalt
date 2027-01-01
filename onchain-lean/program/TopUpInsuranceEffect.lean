import TopUpInsuranceToken
import TopUpInsuranceEvent

namespace Program.TopUpInsuranceEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots resolve identify move)
open TopUpInsuranceInput (Space views)
open TopUpInsuranceHeader (Images)
open TopUpInsuranceCredit (Reload credit provisional finish)
open GovernInput (Frame keyAfter)
variable {q : Slots} {x : Ptr}
open TopUpInsuranceToken (Payment Return)
open TopUpInsuranceEvent (Sources)
open TopUpInsuranceCredit (bytes)
open FundChunk (Chunk)

structure Written (s post : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  insurance : BytesAt post (dataPtr q.ins) (result b n).ins.raw.data
  vault : BytesAt post (dataPtr q.vault) (result b n).vault.raw.data
  source : BytesAt post (dataPtr q.source) (result b n).source.raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (dataPtr q.ins+76) 16 j → ¬inSpanNat (dataPtr q.vault) 165 j →
    ¬inSpanNat (dataPtr q.source) 165 j → post.mem j = s.mem j
  logs : post.logs = (OwnerTriple.logged s [event s.slot b n]).logs
  calls : ∃ inv call, post.cpiTrace = s.cpiTrace ++ [inv] ∧
    post.cpiCalls = s.cpiCalls ++ [call] ∧ CashCall.Matches call (request b n)

theorem off (im : Images s q rt b) (wide : 92 ≤ b.ins.raw.data.length) :
    (dataPtr q.ins+76).toNat = (dataPtr q.ins).toNat+76 :=
  u64_add_ofNat_toNat_noWrap (k:=76) (by have := im.ins.data.fits;omega)

theorem sources (im : Images s q rt b) (wide : 92 ≤ b.ins.raw.data.length)
    (space : Space q b) (ret : Return s z q b n)
    (chunk : Chunk z t (dataPtr q.ins+76) 16 (bytes b n)) : Sources t q b n := by
  have level : t.stackSp.toNat ≤ s.stackSp.toNat := by rw [chunk.level];exact ret.level
  have loc := off im wide
  have src := im.g.info.address
  have dst := im.vault.info.address
  have mk := Nat.le_trans im.low im.market.high
  have above := Nat.le_trans im.low im.ins.high
  obtain ⟨pay,market,iv,v,w,_⟩ := space
  have keep (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat)
      (endAt : j.toNat < (dataPtr q.vault).toNat)
      (no : ¬inSpanNat (dataPtr q.ins+76) 16 j) : t.mem j = s.mem j :=
    (chunk.frame j no).trans (ret.keep j hi (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  refine ⟨⟨FundEvent.move src.bytes ?_,Nat.le_trans level src.above⟩,
    ⟨FundEvent.move im.market.data ?_,Nat.le_trans level mk⟩,
    ⟨FundEvent.move dst.bytes ?_,Nat.le_trans level dst.above⟩,
    ⟨chunk.write.data,by omega⟩⟩
  · intro j lo hi
    rw [asBytes,width] at hi
    exact keep j (Nat.le_trans src.above lo) (by omega) (by unfold inSpanNat;omega)
  · intro j lo hi
    exact keep j (Nat.le_trans mk lo) (by omega) (by unfold inSpanNat;omega)
  · intro j lo hi
    rw [asBytes,width] at hi
    exact keep j (Nat.le_trans dst.above lo) (by omega) (by unfold inSpanNat;omega)

theorem final (im : Images s q rt b) (wide : 92 ≤ b.ins.raw.data.length)
    (space : Space q b) (ret : Return s z q b n)
    (chunk : Chunk z t (dataPtr q.ins+76) 16 (bytes b n))
    (image : BytesAt t (dataPtr q.ins) (insurance b n))
    (emit : GovernEmit.Emits t post (event z.slot b n)) :
    Written s post q b n := by
  have level : t.stackSp.toNat ≤ s.stackSp.toNat := by rw [chunk.level];exact ret.level
  have loc := off im wide
  obtain ⟨_,_,iv,v,w,_⟩ := space
  have hi := Nat.le_trans level im.low
  have transfer := chunk.write.quiet
  have logs := emit.trace
  rw [ret.clock] at logs
  simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at transfer logs
  obtain ⟨inv,call,tr,calls,hit⟩ := ret.calls
  refine ⟨FundEvent.move image ?_,FundEvent.move ret.vault ?_,FundEvent.move ret.source ?_,?_,?_,
    inv,call,logs.2.2.2.1.trans (transfer.2.2.2.1.trans tr),
    logs.2.2.2.2.1.trans (transfer.2.2.2.2.1.trans calls),hit⟩
  · intro j lo _
    exact emit.keep _ (Nat.le_trans (Nat.le_trans hi im.ins.high) lo)
  · intro j lo _
    exact (emit.keep _ (Nat.le_trans (Nat.le_trans hi im.vault.high) lo)).trans
      (chunk.frame _ (by unfold inSpanNat;omega))
  · intro j lo _
    exact (emit.keep _ (Nat.le_trans (Nat.le_trans hi im.source.high) lo)).trans
      (chunk.frame _ (by unfold inSpanNat;omega))
  · intro j lo i v w
    exact (emit.keep _ (Nat.le_trans level lo)).trans ((chunk.frame _ i).trans (ret.keep _ lo v w))
  · simp only [OwnerTriple.logged,logs.2.2.1,transfer.2.2.1,ret.logs]

abbrev tail (q : Slots) (b : Bundle) (n : Ptr) : SolanaM Unit := do
  credit q b n
  TopUpInsurance.event q.g q.market q.ins q.vault n

theorem credited (im : Images s q rt b) (hd : header rt b)
    (space : Space q b) (ret : Return s z q b n) (paid : pays b n) :
    FundSpec.Spec z (tail q b n) (advances b) (fun post => Written s post q b n) := by
  have size := hd.2.1.2.2.1.2.2.1
  have reload := TopUpInsuranceToken.reload im space ret.toPayment
  have step := TopUpInsuranceCredit.checked reload size hd.2.2 paid.2.2.1
  by_cases ok : advances b
  · rw [ite_eq_left ok] at step
    obtain ⟨chunk,image⟩ := TopUpInsuranceCredit.written reload size
    have src := sources im size space ret chunk
    have room : EventBuffer.Layout (finish z q b n) :=
      ⟨ret.event.room,ret.event.below,ret.event.aligned⟩
    obtain ⟨post,logged,em⟩ := TopUpInsuranceEvent.logged src hd.2.1.2.1.2.2.1 room
    have exactRun : tail q b n z = .ok () post := by rw [tail,CollectSequence.bind step];exact logged
    refine ⟨fun _ => ⟨_,exactRun⟩,?_⟩
    intro w op
    rw [exactRun] at op
    cases op
    exact ⟨ok,final im size space ret chunk image em⟩
  · rw [ite_eq_right ok] at step
    refine ⟨fun h => False.elim (ok h),?_⟩
    intro w op
    rw [tail,CollectSequence.refused step] at op
    contradiction

end Program.TopUpInsuranceEffect
