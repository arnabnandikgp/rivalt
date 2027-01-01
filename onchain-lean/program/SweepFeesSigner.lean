import SweepFeesFold
import TopUpInsuranceToken
import CashPay

namespace Program.SweepFeesSigner
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open TopUpInsuranceInput (views)
open TopUpInsuranceToken (Payment)
open GovernInput (Frame keyAfter)
open LeanSVM.Verify.CpiInvokeAuto
open CashPacket (Packet Staged invoke layout)
open CashSigner (group stage)
variable {x : Ptr}

abbrev keys (q : Slots) : CashAccountsRead.Slots :=
  ⟨q.a,q.d,q.m,q.l,q.mint,q.x,q.w,q.v,q.tok,0,q.pid⟩
abbrev beginAt (s : SvmState) (q : Slots) := stage s (dataPtr q.d)
abbrev transfer (q : Slots) (b : Bundle) :=
  Cash.pay q.tok q.w q.mint q.v q.x (amount b) (dataPtr q.d)

structure Input (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : FundBuffer.Source s (dataPtr q.d) b.d.raw.data
  keys : CashCall.Addresses s (views q.ins) (call b)
  live : ∀ a ∈ CashPacket.views (views q.ins), AccWindow a
  room : 624 ≤ s.stackSp.toNat
  high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat

theorem signer {a : Raw} (room : 96 < s.stackSp.toNat)
    (domain : FundBuffer.Source s p a.data) (wide : 82 ≤ a.data.length)
    (keep : ∀ j : Ptr, (CashSigner.base s).toNat ≤ j.toNat → u.mem j = (stage s p).mem j) :
    CashVaultSigner.Signer u (group s) a := by
  let clip : Raw := {a with data := a.data.take 82}
  have width : clip.data.length = 82 := by simp [clip,Nat.min_eq_left wide]
  have part := domain.part 0 82 wide
  simp only [List.drop_zero,show (UInt64.ofNat 0) = 0 by rfl,UInt64.add_zero] at part
  have proof := CashVaultSigner.table room domain.above part.image width keep
  have same (i n : Nat) (h : i+n ≤ 82) : Wire.read clip.data i n = Wire.read a.data i n := by
    simp only [clip,Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 82-i)]
  have bytes : CashSlices.bytes clip = CashSlices.bytes a := by
    simp only [CashSlices.bytes,CashPrincipal.id,byte,same 10 2 (by decide),same 77 1 (by decide)]
  unfold CashVaultSigner.Signer at proof
  rw [bytes] at proof
  exact proof

def actual (s u : SvmState) (q : Slots) (x : Ptr) :=
  (layout (views q.ins) x (group s) 1).call.inv u

structure Sent (s u : SvmState) (q : Slots) (b : Bundle) (x : Ptr) : Prop where
  op : transfer q b s = invoke x (group s) 1 u
  dispatch : Staged (beginAt s q) u (views q.ins) (amount b) (group s) 1 x
  packet : Packet (beginAt s q) u (views q.ins) (amount b) (group s) 1 x
  signed : CashVaultSigner.Signer u (group s) b.d.raw
  matched : ∀ z : SvmState, CashCall.Matches (cpiCallOf u.mem z.mem (actual s u q x)) (call b)

theorem send (im : Input s q b) (wide : 82 ≤ b.d.raw.data.length) :
    ∃ x u, Sent s u q b x := by
  have room := im.room
  have high := im.high
  have fr : Frame s (beginAt s q) 96 := CashSigner.frame (by omega) _
  have level := fr.level
  obtain ⟨x,u,step,packet,built⟩ := CashPacket.prepare (s := beginAt s q) (a := views q.ins)
    (amount b) (group s) 1 (by omega) (by omega) im.live
  have addr : CashCall.Addresses (beginAt s q) (views q.ins) (call b) :=
    ⟨keyAfter im.keys.token fr,keyAfter im.keys.source fr,keyAfter im.keys.mint fr,
      keyAfter im.keys.dest fr,keyAfter im.keys.owner fr,rfl⟩
  have paid : transfer q b s = Cash.issue q.tok q.w q.mint q.v q.x (amount b) (group s) 1
      (beginAt s q) := CashSigner.pay s (keys q) (amount b)
  exact ⟨x,u,paid.trans step,built,packet,signer (by omega) im.domain wide packet.record.above,
    CashCall.decoded packet addr rfl⟩

end Program.SweepFeesSigner
