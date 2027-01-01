import TopUpInsuranceSigned
import JournalOpenRights

namespace Program.TopUpInsuranceFunds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve identify move)
open TopUpInsuranceAlias (many bundleRows splitSlots)
open TopUpInsuranceToken (Stack)
open TopUpInsuranceAddress (Service)
open TopUpInsuranceEffect (Written)
open MarketReservesInput (Reference)
open BankWire (message)
open GovernProof (Success)
variable {ev : Bytes}
open TopUpInsuranceWire (Slots)
variable {q : Slots}

abbrev sourceBalance (t : SvmState) (q : Slots) := (t.readU64 (dataPtr q.source+64)).toNat
abbrev vaultBalance (t : SvmState) (q : Slots) := (t.readU64 (dataPtr q.vault+64)).toNat
abbrev reserveBalance (t : SvmState) (q : Slots) := (t.readU64 (dataPtr q.ins+76)).toNat
abbrev nextSequence (t : SvmState) (q : Slots) := (t.readU64 (dataPtr q.ins+84)).toNat

/-- Physical and accounting effects are equal. No donated surplus is
credited, and there is no movement to a settlement shard or journal. -/
structure Exact (t : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  positive : 0 < n.toNat
  debit : sourceBalance t q+n.toNat = (wallet b).toNat
  credit : vaultBalance t q = (physical b).toNat+n.toNat
  posted : reserveBalance t q = (funded b).toNat+n.toNat
  advanced : nextSequence t q = (sequence b).toNat+1
  cap : reserveBalance t q ≤ 1000000000000000
  backed : reserveBalance t q ≤ vaultBalance t q
  conserved : sourceBalance t q+vaultBalance t q = (wallet b).toNat+(physical b).toNat
  surplus : vaultBalance t q-reserveBalance t q = (physical b).toNat-(funded b).toNat
  separate : b.source.raw.account.key ≠ b.vault.raw.account.key

theorem ledger (wide : 92 ≤ b.ins.raw.data.length) (w : Written s t q b n) :
    t.readU64 (dataPtr q.ins+76) = funded b+n ∧
    t.readU64 (dataPtr q.ins+84) = sequence b+1 := by
  have room : 84+8 ≤ (write64 b.ins.raw.data 76 (funded b+n)).length := by
    rw [length64 _ _ _ (by omega)];exact wide
  have image : BytesAt t (dataPtr q.ins) (insurance b n) := w.insurance
  have len : (insurance b n).length = b.ins.raw.data.length := by
    rw [insurance,length64 _ _ _ room,length64 _ _ _ (by omega)]
  have first := OwnerImage.read64 image 76 (by rw [len];omega)
  have last := OwnerImage.read64 image 84 (by rw [len];exact wide)
  rw [insurance,disjoint64 _ _ _ room 76 8 (by decide),read_write64 _ _ _ (by omega)] at first
  rw [insurance,read_write64 _ _ _ room] at last
  exact ⟨UInt64.toNat_inj.mp first,UInt64.toNat_inj.mp last⟩

theorem balances (ok : approved rt msg b) (w : Written s t q b (amount msg)) :
    Exact t q b (amount msg) := by
  obtain ⟨⟨_,diff,head,_,_,_,pos,back,cap,fit⟩,⟨_,_,enough,_⟩,advance⟩ := ok
  have hd := head.2.2
  have v := hd.2.2.2.2.1.2.2.1
  have a := hd.2.2.2.2.2.2.2.1
  have dst := TopUpInsuranceCredit.readPaid (x:=b.vault.raw)
    (n:=physical b+amount msg) w.vault v
  have src := TopUpInsuranceCredit.readPaid (x:=b.source.raw)
    (n:=wallet b-amount msg) w.source a
  simp only [loadU64,rawLoadU64,SvmStep.ok.injEq,and_true] at dst src
  obtain ⟨book,count⟩ := ledger head.2.1.2.2.1.2.2.1 w
  have srcNat : sourceBalance t q = (wallet b).toNat-(amount msg).toNat := by
    rw [sourceBalance,src,UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr enough)]
  have vaultNat : vaultBalance t q = (physical b).toNat+(amount msg).toNat := by
    rw [vaultBalance,dst,UInt64.toNat_add,Nat.mod_eq_of_lt fit]
  have ledgerNat : reserveBalance t q = (funded b).toNat+(amount msg).toNat := by
    rw [reserveBalance,book,UInt64.toNat_add,Nat.mod_eq_of_lt (by omega)]
  have seqNat : nextSequence t q = (sequence b).toNat+1 := by
    rw [nextSequence,count,UInt64.toNat_add,show (1:Ptr).toNat = 1 by rfl,Nat.mod_eq_of_lt advance]
  refine ⟨pos,by omega,vaultNat,ledgerNat,seqNat,by omega,by omega,by omega,by omega,?_⟩
  have unique := diff.1
  simp only [fixed,List.map_cons,List.map_nil,List.nodup_cons,List.mem_cons] at unique
  exact fun eq => unique.2.2.2.2.2.1 (.inl eq.symm)

theorem preserve (wide : 92 ≤ b.ins.raw.data.length) (n : Ptr) (i k : Nat) (fit : i+k ≤ 76) :
    Wire.read (insurance b n) i k = Wire.read b.ins.raw.data i k := by
  have room : 84+8 ≤ (write64 b.ins.raw.data 76 (funded b+n)).length := by
    rw [length64 _ _ _ (by omega)];exact wide
  rw [insurance,disjoint64 _ _ _ room i k (.inl (by omega)),disjoint64 _ _ _ (by omega) i k (.inl fit)]

theorem bound (ok : approved rt msg b) (f : JournalOpenRule.Fixed) :
    JournalOpenRights.Reserve rt
      {f with dom := b.domain,market := b.market,insurance := (result b (amount msg)).ins}
      b.vault.raw.account.key b.mint.raw.account.key b.auth.raw.account.key := by
  obtain ⟨⟨_,_,head,parent,⟨_,_,_,auth,vault,recorded⟩,_⟩,_⟩ := ok
  have pre := preserve (b:=b) head.2.1.2.2.1.2.2.1 (amount msg)
  refine ⟨?_,parent.2.2.2.2.2,?_,?_⟩
  · change BitVec.ofNat 256 (Wire.read (insurance b (amount msg)) 42 32) = _
    rw [pre 42 32 (by decide)]
    exact recorded
  · simp only [result,byte,pre 74 1 (by decide)]
    exact vault
  · simp only [result,byte,pre 75 1 (by decide)]
    exact auth

end Program.TopUpInsuranceFunds
