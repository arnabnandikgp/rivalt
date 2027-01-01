import MakerDynamic

namespace Program.MakerDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic

structure Input (s : SvmState) (actor book acc ix clk : Ptr) (e : MakerRule.Env)
    (who b a : Raw) (msg : Bytes) : Prop where
  commit : MakerCommit.Input s book (data acc) b a
  keyAt : AccountImage.KeyAt s (name actor) who.account.key
  record : BytesAt s (data book) b.data
  instruction : BytesAt s ix msg
  size : 619 ≤ b.data.length
  width : 32 ≤ msg.length
  signer : who.signer = true
  clock : ObserveTime.Values s clk ⟨e.slot.toNat,e.unix⟩

def error (e : MakerRule.Env) (who b a : Raw) (q : Terms) :=
  MakerChecks.fault (who.account.key == key b 10) (who.account.key == key b 142)
    e.slot (word b 174) (word b 182) (word a 50) (UInt64.ofNat q.epoch)
    (UInt64.ofNat q.previous) (UInt64.ofNat q.anchor) (UInt64.ofBitVec (BitVec.ofInt 64 e.unix))

theorem step (h : Input s actor book acc ix clk e who b a msg) :
    checks actor book acc ix clk s =
      match error e who b a (terms msg) with
      | some c => .err c s
      | none => MakerCommit.finish book (data acc) (word b 182) (word a 50)
          (UInt64.ofNat (terms msg).anchor) e.slot (UInt64.ofBitVec (BitVec.ofInt 64 e.unix)) s := by
  have nb := h.size
  have na := h.commit.size
  have ni := h.width
  have first : AccountImage.KeyAt s (data book+10) (key b 10) :=
    AccountImage.asKey h.record 10 (by omega)
  have second : AccountImage.KeyAt s (data book+142) (key b 142) :=
    AccountImage.asKey h.record 142 (by omega)
  have sl : s.readU64 clk = e.slot := UInt64.toNat_inj.mp h.clock.slot
  have tm : s.readU64 (clk+32) = UInt64.ofBitVec (BitVec.ofInt 64 e.unix) := by
    have eq : (s.readU64 (clk+32)).toBitVec.toInt = e.unix := h.clock.now
    rw [← eq,← UInt64.toBitVec_inj]
    exact BitVec.ofInt_toInt.symm
  have exp : s.readU64 (data book+174) = word b 174 := OwnerRead.wordAt h.record 174 (by omega)
  have ep : s.readU64 (data book+182) = word b 182 := OwnerRead.wordAt h.record 182 (by omega)
  have pr : s.readU64 (data acc+50) = word a 50 := OwnerRead.wordAt h.commit.data 50 (by omega)
  have read (i : Nat) (fit : i+8 ≤ msg.length) :
      s.readU64 (ix+UInt64.ofNat i) = UInt64.ofNat (Wire.read msg i 8) := by
    rw [← read64 h.instruction i fit, UInt64.ofNat_toNat]
  have x : s.readU64 (ix+8) = UInt64.ofNat (terms msg).epoch := read 8 (by omega)
  have y : s.readU64 (ix+16) = UInt64.ofNat (terms msg).previous := read 16 (by omega)
  have z : s.readU64 (ix+24) = UInt64.ofNat (terms msg).anchor := read 24 (by omega)
  rw [loaded (FundReportInput.same h.keyAt first) (FundReportInput.same h.keyAt second),
    sl,tm,exp,ep,pr,x,y,z,error]
  cases MakerChecks.fault (who.account.key == key b 10) (who.account.key == key b 142)
    e.slot (word b 174) (word b 182) (word a 50) (UInt64.ofNat (terms msg).epoch)
    (UInt64.ofNat (terms msg).previous) (UInt64.ofNat (terms msg).anchor)
    (UInt64.ofBitVec (BitVec.ofInt 64 e.unix)) <;> rfl

end Program.MakerDecision
