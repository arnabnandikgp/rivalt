import CancelIsolated
import LaneEndWitnessHeader
import RouteRule

namespace Program.CancelIsolatedRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr)
open CollectSequence (bind)
open LaneEndWitnessHeader (View)
variable {s t : SvmState} {a pid m r l p out : Ptr} {owner parent : Key} {ip rec listing : Raw}

def Decoded (ip : Raw) (owner : Key) :=
  FirmPermitHeader.Valid ip owner 157 0x3e53b672c047a967 ∧ ip.executable = false

def Header (ip : Raw) (owner : Key) := ip.account.writable = true ∧ Decoded ip owner

abbrev Identity (ip : Raw) (parent : Key) (listing : Raw) :=
  byte ip 8 = 7 ∧ byte ip 44 = 0 ∧ key ip 10 = parent ∧
    read ip.data 53 4 = read listing.data 42 4

abbrev Orders (ip rec : Raw) := byte rec 81 = 2 ↔ 0 < read ip.data 145 4

theorem header (v : View s a ip) (id : Address.Stored s pid owner) :
    CancelIsolated.header a pid s = .ok out t ↔ Header ip owner ∧ out = dataPtr a ∧ t = s := by
  have writable : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ ip.account.writable = true := by
    rw [← v.writable,bne_iff_ne]
  simp only [CancelIsolated.header,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,writable]
  constructor
  · rintro ⟨_,⟨pass,rfl⟩,ok⟩
    obtain ⟨info,off,rest⟩ := (LaneEndWitnessHeader.header v id (by decide) t out).mp ok
    exact ⟨⟨pass,info,off⟩,rest⟩
  · rintro ⟨⟨pass,info,off⟩,rest⟩
    exact ⟨s,⟨pass,rfl⟩,(LaneEndWitnessHeader.header v id (by decide) t out).mpr ⟨info,off,rest⟩⟩

theorem denied (v : View s a ip) (id : Address.Stored s pid owner) (bad : ¬Header ip owner) :
    CancelIsolated.header a pid s = .err (if ip.account.writable then 6004 else 6028) s := by
  have flag : AccountView.isWritable a s = .ok ip.account.writable s := by rw [← v.writable];rfl
  rw [CancelIsolated.header,requireWritable,AccountView.requireWritable]
  by_cases yes : ip.account.writable = true
  · rw [ite_eq_left yes]
    have check : (do SolanaM.require (← AccountView.isWritable a) 6028) s = .ok () s := by
      rw [bind flag,yes];rfl
    rw [bind check]
    exact LaneEndWitnessHeader.denied v id (by decide) (fun valid => bad ⟨yes,valid⟩)
  · simp only [Bind.bind,SolanaM.bind,flag,yes]
    rfl

theorem identity (ma : AccountImage.KeyAt s m parent) (pos : BytesAt s p ip.data)
    (len : ip.data.length = 157) (list : BytesAt s l listing.data) (size : listing.data.length = 83) :
    CancelIsolated.identity m l p s = if Identity ip parent listing then .ok () s else .err 6023 s := by
  have link : pubkeyEq (p+10) m s = .ok (key ip 10 == parent) s :=
    FundReportInput.same (AccountImage.asKey pos 10 (by omega)) ma
  have version : s.readU8 (p+8) = byte ip 8 := AccountImage.asByte pos 8 (by omega)
  have closed : s.readU8 (p+44) = byte ip 44 := AccountImage.asByte pos 44 (by omega)
  have market : (s.readU32 (p+53)).toNat = read ip.data 53 4 := read32 pos 53 (by omega)
  have target : (s.readU32 (l+42)).toNat = read listing.data 42 4 := read32 list 42 (by omega)
  rw [CancelIsolated.identity,bind link,bind (RouteRule.byteLoad ..),bind (RouteRule.byteLoad ..),
    bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..)]
  simp only [SolanaM.require,Bool.and_eq_true,beq_iff_eq,version,closed,
    ← UInt32.toNat_inj,market,target,Identity,and_assoc]
  split <;> rfl

theorem orders (pos : BytesAt s p ip.data) (len : ip.data.length = 157)
    (record : BytesAt s r rec.data) (size : rec.data.length = 124) :
    CancelIsolated.orders r p s = if Orders ip rec then .ok () s else .err 6023 s := by
  have flag : s.readU8 (r+81) = byte rec 81 := AccountImage.asByte record 81 (by omega)
  have num : (s.readU32 (p+145)).toNat = read ip.data 145 4 := read32 pos 145 (by omega)
  rw [CancelIsolated.orders,bind (RouteRule.byteLoad ..),bind (RouteRule.intLoad ..)]
  have eq : ((s.readU8 (r+81) == 2) == (s.readU32 (p+145) != 0)) = true ↔ Orders ip rec := by
    rw [flag,beq_iff_eq,Bool.eq_iff_iff,beq_iff_eq,bne_iff_ne,ne_eq,← UInt32.toNat_inj,
      num,UInt32.toNat_zero,Orders]
    exact iff_congr Iff.rfl (by omega)
  simp only [SolanaM.require,eq]
  split <;> rfl

end Program.CancelIsolatedRead
