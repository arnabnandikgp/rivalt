import MakerQuoteCapacity
import MakerInitEmit

namespace Program.MakerQuoteReply
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open EventBuffer
open FundBuffer (Source)
open MakerInitRule (part)
variable {s t : SvmState} {ix : Ptr} {msg : Bytes}

def reply (msg : Bytes) (seq amount remaining anchor : Ptr) :=
  part msg 8 134 ++ encode 8 seq.toNat ++ encode 8 amount.toNat ++
    encode 8 remaining.toNat ++ encode 8 anchor.toNat

def Returned (s t : SvmState) (bs : Bytes) :=
  traceOf t = traceOf {s with returnData := bs,returnDataProgramId := s.callerProgramId} ∧
  t.callerProgramId = s.callerProgramId ∧
  ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → t.mem j = s.mem j

theorem delivery {p : Ptr} {bs : Bytes} (frame : Sized 168 s t p bs)
    (nonzero : p ≠ 0) (len : bs.length = 166) (same : t.callerProgramId = s.callerProgramId) :
    ∃ u, setReturnData p 166 t = .ok () u ∧ Returned s u bs := by
  have payload := EventBuffer.read frame.bytes
  rw [len] at payload
  refine ⟨{t with returnData := bs,returnDataProgramId := s.callerProgramId},
    (setReturnData_ok_iff ..).mpr ⟨by decide,.inr nonzero,?_⟩,?_,same,frame.keeps⟩
  · rw [same,show (166:Ptr).toNat = 166 by rfl,payload]
  · have trace := frame.trace
    simp only [traceOf,Prod.mk.injEq] at trace ⊢
    exact ⟨trace.1,trace.2.1,trace.2.2.1,trace.2.2.2.1,trace.2.2.2.2.1,trivial,trivial,trace.2.2.2.2.2.2.2⟩

theorem run (data : Source s ix msg) (size : 142 ≤ msg.length) (room : 168 < s.stackSp.toNat)
    (seq amount remaining anchor : Ptr) :
    ∃ u, MakerQuote.respond ix seq amount remaining anchor s = .ok () u ∧
      Returned s u (reply msg seq amount remaining anchor) := by
  let p := s.stackSp-168
  have lev : p.toNat+168 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 168 ≤ _;omega),show (168:Ptr).toNat = 168 by rfl]
    omega
  have nz : p ≠ 0 := by
    intro he
    rw [he,show (0:Ptr).toNat = 0 by rfl] at lev
    omega
  have a := startAt 168 s p (by omega)
  have src := data.part 8 134 size
  have len : ((msg.drop 8).take 134).length = 134 := by simp;omega
  obtain ⟨op,b⟩ := copyAt a src.image src.above p 134 (by simp) len (by decide) (by decide)
  rw [List.nil_append] at b
  have c := wide b (p+134) seq (by rw [len];rfl) (by rw [len];decide)
  have d := wide c (p+142) amount (by rw [List.length_append,len,width];rfl)
    (by simp only [List.length_append,len,width];decide)
  have e := wide d (p+150) remaining (by simp only [List.length_append,len,width];rfl)
    (by simp only [List.length_append,len,width];decide)
  have f := wide e (p+158) anchor (by simp only [List.length_append,len,width];rfl)
    (by simp only [List.length_append,len,width];decide)
  obtain ⟨u,send,ok⟩ := delivery f nz (by simp only [List.length_append,len,width]) rfl
  refine ⟨u,?_,ok⟩
  have alloc : stackAlloc 168 s = .ok p {s with stackSp := p} := rfl
  rw [MakerQuote.respond,MakerClock.bind alloc]
  erw [MakerClock.bind op]
  exact send

end Program.MakerQuoteReply
