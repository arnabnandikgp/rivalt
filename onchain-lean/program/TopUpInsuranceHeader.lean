import TopUpInsuranceWire
import MarketReservesHeader

namespace Program.TopUpInsuranceHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots slots resolve)
open BankSlot (Slot)
variable {q : Slots} {r : Row}
open MarketReservesHeader (record token)

structure Parents (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  program : Address.Stored s q.pid rt.env.program
  domain : Slot s q.domain b.domain.raw b.domain.funds
  market : Slot s q.market b.market.raw b.market.funds
  ins : Slot s q.ins b.ins.raw b.ins.funds

structure Tokens (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  mint : Slot s q.mint b.mint.raw b.mint.funds
  vault : Slot s q.vault b.vault.raw b.vault.funds
  source : Slot s q.source b.source.raw b.source.funds
  token : Slot s q.token b.token.raw b.token.funds

structure Images (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop
    extends Parents s q rt b, Tokens s q b where
  g : Slot s q.g b.g.raw b.g.funds
  auth : Address.Stored s (keyPtr (resolve s q)) b.auth.raw.account.key

theorem records (im : Parents s q rt b) :
    TopUpInsurance.records q.domain q.market q.ins q.pid s = .ok () t ↔ typed rt b ∧ t = s := by
  have view {a : Ptr} {raw : Raw} {v : Ptr} (f : Slot s a raw v) : MakerHeader.Image s a raw :=
    ⟨f.info,Nat.le_trans im.low f.high,f.data,by have := f.data.1;have := f.high;have : 0 < ACC_MEM_LO.toNat := (by decide);omega⟩
  have dom := record (r := b.domain) (n := 82) (tag := 0x1b7329923fe7bfa7)
    (view im.domain) im.domain.balance im.program (by decide)
  have mkt := record (r := b.market) (n := 83) (tag := 0x9ac6e30037d5bedb)
    (view im.market) im.market.balance im.program (by decide)
  have ins := record (r := b.ins) (n := 92) (tag := 0xe1970b03a7939a88)
    (view im.ins) im.ins.balance im.program (by decide)
  simp only [TopUpInsurance.records,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,d,_,m,_,i,w,rfl⟩
    obtain ⟨d',rfl⟩ := (dom _).mp d
    obtain ⟨m',rfl⟩ := (mkt _).mp m
    obtain ⟨i',rfl⟩ := (ins _).mp i
    exact ⟨⟨d',m',i',im.ins.writable.mp w⟩,rfl⟩
  · rintro ⟨⟨d,m,i,w⟩,rfl⟩
    exact ⟨_,(dom _).mpr ⟨d,rfl⟩,_,(mkt _).mpr ⟨m,rfl⟩,_,(ins _).mpr ⟨i,rfl⟩,
      im.ins.writable.mpr w,rfl⟩

theorem size {p v : Ptr} {raw : Raw} (slot : Slot s p raw v) (n : Ptr) :
    s.readU64 (p+ABI.accDataLenOffset) = n ↔ raw.data.length = n.toNat := by
  have lt : raw.data.length < 2^64 := by
    have := slot.data.1
    have := slot.high
    have : 0 < ACC_MEM_LO.toNat := by decide
    omega
  have len := OwnerAdmission.readLength slot.info (UInt64.ofNat raw.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt])
  rw [len,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt lt]

theorem assetChecked {tok : Ptr} (slot : Slot s p r.raw r.funds)
    (id : Address.Stored s (keyPtr tok) CreateDomainToken.classic) :
    TopUpInsurance.asset p tok s = .ok () t ↔ asset r ∧ t = s := by
  have wide := size slot 165
  have state (ok : r.raw.data.length = 165) : s.mem (dataPtr p+108) = byte r.raw 108 :=
    AccountImage.asByte slot.data 108 (by omega)
  have owner := AccountImage.keyEq slot.info.program.bytes.data id.bytes.data
  simp only [TopUpInsurance.asset,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU8,rawLoadU8,rawLoadU64,
    Owner.check,SvmStep.ok.injEq,require_ok_iff,beq_iff_eq,bne_iff_ne,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨w,rfl⟩,_,⟨own,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,⟨len,rfl⟩,_,_,⟨rfl,rfl⟩,active,rfl⟩
    have width := wide.mp len
    exact ⟨⟨slot.writable.mp w,owner.mp own,width,by rw [←state width];exact active⟩,rfl⟩
  · rintro ⟨⟨w,own,len,active⟩,rfl⟩
    have equal := wide.mpr len
    exact ⟨_,⟨slot.writable.mpr w,rfl⟩,_,⟨owner.mpr own,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨by rw [equal];exact UInt64.le_refl _,rfl⟩,_,⟨equal,rfl⟩,_,_,⟨rfl,rfl⟩,
      by rw [←state len] at active;exact active,rfl⟩

theorem assetsChecked (im : Tokens s q b) :
    TopUpInsurance.assets q.mint q.vault q.source q.token s = .ok () t ↔ assets b ∧ t = s := by
  have owner := AccountImage.keyEq im.mint.info.program.bytes.data im.token.info.address.bytes.data
  have wide := size im.mint 82
  have classic (eq : b.token.raw.account.key = CreateDomainToken.classic) :
      Address.Stored s (keyPtr q.token) CreateDomainToken.classic := eq ▸ im.token.info.address
  simp only [TopUpInsurance.assets,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,Owner.check,
    require_ok_iff,AccountView.dataLen,rawLoadU64,SvmStep.ok.injEq,beq_iff_eq]
  constructor
  · rintro ⟨_,tok,_,⟨own,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨width,rfl⟩,_,v,w⟩
    obtain ⟨k,e,rfl⟩ := (token im.token).mp tok
    obtain ⟨v',rfl⟩ := (assetChecked im.vault (classic k)).mp v
    obtain ⟨w',rfl⟩ := (assetChecked im.source (classic k)).mp w
    exact ⟨⟨k,e,(owner.mp own).trans k,wide.mp width,v',w'⟩,rfl⟩
  · rintro ⟨⟨k,e,own,width,v,w⟩,rfl⟩
    exact ⟨_,(token im.token).mpr ⟨k,e,rfl⟩,_,⟨owner.mpr (own.trans k.symm),rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨wide.mpr width,rfl⟩,_,(assetChecked im.vault (classic k)).mpr ⟨v,rfl⟩,
      (assetChecked im.source (classic k)).mpr ⟨w,rfl⟩⟩

end Program.TopUpInsuranceHeader
