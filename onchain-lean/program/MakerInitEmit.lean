import MakerInitEvent

namespace Program.MakerInitEmit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open FundBuffer (Prefix Source)
open EventBuffer
open Governance (asBytes)

abbrev tag : Ptr := 0x0c7794cad156a32d
abbrev pos (s : SvmState) := s.stackSp-664

def start : SolanaM Ptr := do
  let p ← stackAlloc 664
  storeU64 p 0 (p+16)
  storeU64 p 8 646
  storeU64 (p+16) 0 tag
  storeU8 (p+16) 8 1
  return p

theorem head (room : 664 ≤ s.stackSp.toNat) :
    ∃ t, start s = .ok (pos s) t ∧ Prefix 664 s t (pos s)
      (descriptor (pos s) 646 ++ encode 8 tag.toNat ++ [1]) 9 := by
  let p := pos s
  have lev : p.toNat+664 = s.stackSp.toNat := by
    unfold p pos
    rw [u64_sub_toNat_noWrap (by change 664 ≤ _;omega),show (664:Ptr).toNat = 664 by rfl]
    omega
  have a := startAt 664 s p (by omega)
  have b := wide a p (p+16) (by simp) (by decide)
  have c := wide b (p+8) 646 (by simp [width]) (by simp [width])
  have d := wide c (p+16) tag (by simp [width]) (by simp [width])
  have e := single d (p+16+8) 1 (by simp [width,UInt64.add_assoc]) (by simp [width])
  rw [List.nil_append] at e
  refine ⟨_,?_,e,by simp [descriptor,width]⟩
  have alloc : stackAlloc 664 s = .ok p {s with stackSp := p} := rfl
  simp only [start,Bind.bind,SolanaM.bind,alloc,storeU64,rawStoreU64,storeU8,rawStoreU8,
    UInt64.add_zero]
  rfl

theorem run (size : 577 ≤ msg.length) (room : 664 ≤ s.stackSp.toNat)
    (key : Source s (AccountView.keyPtr book) (asBytes b.account.key))
    (data : Source s (AccountView.dataPtr book) (bookData who msg bb)) :
    ∃ t, MakerInit.emit book s = .ok () t ∧ GovernEmit.Emits s t (configured who b msg) := by
  obtain ⟨len,_,eventLen⟩ := MakerInitRule.lengths size who b bb bb
  obtain ⟨t,op,h⟩ := head room
  obtain ⟨u,o1,a1⟩ := h.copy key 32 (width ..)
  obtain ⟨v,o2,a2⟩ := a1.field data 42 96 (by rw [len];decide)
  obtain ⟨w,o3,a3⟩ := a2.field data 10 32 (by rw [len];decide)
  obtain ⟨x,o4,a4⟩ := a3.field data 182 8 (by rw [len];decide)
  obtain ⟨y,o5,a5⟩ := a4.field data 142 40 (by rw [len];decide)
  obtain ⟨z,o6,a6⟩ := a5.field data 190 429 (by rw [len];decide)
  have final : Prefix 664 s z (pos s) (descriptor (pos s) 646 ++ configured who b msg) 646 := by
    rw [← MakerInitEvent.payload who b bb size]
    simp only [MakerInitEvent.body,part,List.append_assoc] at a6 ⊢
    exact a6
  have logged := finishAt 646 (by decide) final.frame eventLen
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  have cut : MakerInit.emit book = (do
      let p ← start
      let d := AccountView.dataPtr book
      memcpy (p+16+9) (AccountView.keyPtr book) 32
      memcpy (p+16+41) (d+42) 96
      memcpy (p+16+137) (d+10) 32
      memcpy (p+16+169) (d+182) 8
      memcpy (p+16+177) (d+142) 40
      memcpy (p+16+217) (d+190) 429
      sysLogData p 1) := by
    simp only [MakerInit.emit,start,GovernRole.assoc,CreateInvoke.pureBind,tag]
  rw [cut,MakerClock.bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  exact logged

end Program.MakerInitEmit
