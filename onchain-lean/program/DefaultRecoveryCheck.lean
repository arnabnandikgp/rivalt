import DefaultRecoveryInput

namespace Program.DefaultRecoveryCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryHeader (Original Images publicPart)
open AdlPermitHeader (vector privatePart)
open MarketReservesHeader (marker)
open CollectSequence (bind)

theorem original (ok : headers q s = .ok () t) : Original s q := by
  rw [headers,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨w,op,tail⟩ := ok
  simp only [DefaultRecovery.publicRows,bind_ok_iff,OwnerContext.one,
    requireSigner_ok_iff,requireWritable_ok_iff] at op
  obtain ⟨_,⟨_,rfl⟩,_,d,_,m,_,st,_,role,_,risk,_,_,f,_,valid,_,rfl⟩ := op
  obtain ⟨hd,rfl⟩ := marker d
  obtain ⟨hm,rfl⟩ := marker m
  obtain ⟨hs,rfl⟩ := marker st
  obtain ⟨ho,rfl⟩ := marker role
  obtain ⟨hk,rfl⟩ := marker risk
  rw [RouteRule.byteLoad] at f
  cases f
  obtain ⟨_,rfl⟩ := (require_ok_iff ..).mp valid
  have op := tail
  have parts (q : Slots) : AdlPermitAccounts.privateRows q.e q.ma q.ip q.l q.r q.pid = (do
      MarketReserves.record q.e q.pid 198 0x1a9593cbca88e89e
      MarketReserves.record q.ma q.pid 162 0x30a1c450c38e1198
      vector q.ma
      MarketReserves.record q.ip q.pid 157 0x3e53b672c047a967
      MarketReserves.record q.l q.pid 64 0xd6f0d82b7c842afb
      MarketReserves.record q.r q.pid 124 0xa82d6fe0ceb6c985 : SolanaM Unit) := rfl
  rw [parts] at op
  simp only [bind_ok_iff,OwnerContext.one] at op
  obtain ⟨_,e,_,ma,_,vec,_,ip,_,l,r⟩ := op
  obtain ⟨he,rfl⟩ := marker e
  obtain ⟨ha,rfl⟩ := marker ma
  simp only [vector,Owner.check,loadU32,rawLoadU32,AccountView.dataLen,rawLoadU64,
    Bind.bind,SolanaM.bind,require_ok_iff] at vec
  obtain ⟨_,rfl⟩ := vec
  obtain ⟨hi,rfl⟩ := marker ip
  obtain ⟨hl,rfl⟩ := marker l
  obtain ⟨hr,rfl⟩ := marker r
  exact ⟨hd,hm,hs,ho,hk,he,ha,hi,hl,hr⟩

theorem checked (h : StartInput.Input s p len xs rt (rows b rest)) :
    headers (slots p xs len) s = .ok () t ↔ distinct b ∧ header rt b ∧ t = s := by
  constructor
  · intro op
    have o := original op
    have im := DefaultRecoveryInput.images h o
    simp only [headers,bind_ok_iff,OwnerContext.one] at op
    obtain ⟨u,first,next⟩ := op
    obtain ⟨pub,rfl⟩ := (publicPart im).mp first
    obtain ⟨priv,rfl⟩ := (privatePart im).mp next
    exact ⟨(DefaultRecoveryInput.canonical h).mp o,⟨pub,priv⟩,rfl⟩
  · rintro ⟨diff,⟨pub,priv⟩,rfl⟩
    have im := DefaultRecoveryInput.images h ((DefaultRecoveryInput.canonical h).mpr diff)
    simp only [headers,bind_ok_iff,OwnerContext.one]
    exact ⟨_,(publicPart im).mpr ⟨pub,rfl⟩,(privatePart im).mpr ⟨priv,rfl⟩⟩

end Program.DefaultRecoveryCheck
