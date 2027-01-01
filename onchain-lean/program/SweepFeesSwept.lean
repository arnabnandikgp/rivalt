import SweepFeesSweptInput

namespace Program.SweepFeesSwept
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
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet prior)
open SweepFeesPair (splitLen staged stagedLen)
open SweepFeesLedger (debitLive laneLive)
open SweepFeesSweptInput (Sources balance sizes)

def emit (q : Slots) (b : Bundle) :=
  SweepFees.swept q.d q.m (dataPtr q.f) (dataPtr q.i) q.v q.w (amount b)

theorem parts (q : Slots) (b : Bundle) :
    emit q b = (do
      let p ← FundBuffer.header 184 168 0xaccaaa4a8873da60
      let e := p+16
      memcpy (e+9) (keyPtr q.d) 32
      memcpy (e+41) (dataPtr q.m+42) 4
      memcpy (e+45) (dataPtr q.f+42) 2
      storeU64 e 47 (amount b)
      memcpy (e+55) (keyPtr q.w) 32
      memcpy (e+87) (keyPtr q.v) 32
      (do storeU64 e 119 (← loadU64 (dataPtr q.i) 76) : SolanaM Unit)
      (do storeU64 e 127 (← loadU64 (dataPtr q.f) 44) : SolanaM Unit)
      let old ← loadU8 (dataPtr q.f) 60
      storeU8 e 135 old
      (do storeU64 e 136 (← loadU64 (dataPtr q.w) 64) : SolanaM Unit)
      (do storeU64 e 144 (← loadU64 (dataPtr q.v) 64) : SolanaM Unit)
      (do storeU64 e 152 (← loadU64 (dataPtr q.f) 61) : SolanaM Unit)
      (do storeU64 e 160 (← loadU64 (dataPtr q.i) 84) : SolanaM Unit)
      sysLogData p 1) := by
  simp only [emit,SweepFees.swept,FundBuffer.header,Owner.seed,UInt64.zero_add,GovernRole.assoc,
    CreateInvoke.pureBind]

set_option maxHeartbeats 800000 in
theorem logged (head : header rt b) (src : Sources s q b) (ok : accounting b) (fit : bounds b)
    (room : 184 ≤ s.stackSp.toNat) :
    ∃ t, emit q b s = .ok () t ∧ GovernEmit.Emits s t (swept b) := by
  have wide : 83 ≤ b.m.raw.data.length := head.1.2.1.2.2.1
  obtain ⟨_,fw,_,_,_⟩ := widths head
  obtain ⟨fee,ins,vs,ws⟩ := sizes head
  obtain ⟨posted,_,fract,fseq⟩ := SweepFeesLedger.fees fw ok fit
  obtain ⟨fund,iseq,source,dest⟩ := SweepFeesFunds.insurance head ok fit
  have carryEq : byte (result b).f.raw 60 = UInt8.ofNat (fraction b) := by
    rw [←fract,carry,UInt8.ofNat_toNat]
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 184 168 0xaccaaa4a8873da60
    (by decide) (by decide) room
  obtain ⟨_,o1,a⟩ := h.copy src.domain 32 (width ..)
  obtain ⟨_,o2,c⟩ := a.field src.market 42 4 (by omega)
  obtain ⟨_,o3,d⟩ := c.field src.fees 42 2 (by omega)
  obtain ⟨_,o4,e⟩ := constant d (amount b)
  obtain ⟨_,o5,f⟩ := e.copy src.source 32 (width ..)
  obtain ⟨_,o6,g⟩ := f.copy src.vault 32 (width ..)
  obtain ⟨_,o7,i⟩ := balance g src.insurance 76 _ (by omega) fund
  obtain ⟨u,o8,j⟩ := balance i src.fees 44 _ (by omega) posted
  have old : loadU8 (dataPtr q.f) 60 u = .ok (UInt8.ofNat (fraction b)) u := by
    simp only [loadU8,rawLoadU8,SvmState.readU8,prior j src.fees fee,carryEq]
  obtain ⟨_,o9,k⟩ := octet j (UInt8.ofNat (fraction b))
  obtain ⟨_,o10,l⟩ := balance k src.before 64 _ (by omega) source
  obtain ⟨_,o11,m⟩ := balance l src.after 64 _ (by omega) dest
  obtain ⟨_,o12,y⟩ := balance m src.fees 61 _ (by omega) fseq
  obtain ⟨z,o13,final⟩ := balance y src.insurance 84 _ (by omega) iseq
  let p := s.stackSp-184
  have bytes : EventBuffer.Sized 184 s z p (descriptor p 168 ++ swept b) := by
    have frame := final.frame
    have lane := SweepFeesSweptInput.lane fw
    unfold field at lane
    rw [SweepFeesMath.amountNat ok,lane] at frame
    simp only [headerBytes,swept,field,List.append_assoc] at frame ⊢
    exact frame
  have size : (swept b).length = 168 := by
    simp only [swept,width,field,asBytes,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have done := EventBuffer.finishAt 168 (by decide) bytes size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ bytes.trace,bytes.keeps⟩
  rw [parts,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o8,?_⟩
  rw [bind old]
  refine (bind_ok_iff ..).mpr ⟨(),_,o9,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o10,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o11,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o12,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,o13,done⟩

end Program.SweepFeesSwept
