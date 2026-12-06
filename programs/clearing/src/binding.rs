//! Firm collateral-lane terms are owned by clearing. The maker signs publication and repricing.
use super::*;
use maker_interface::binding::BindingTerms;

#[account(borsh)]
#[derive(InitSpace)]
pub struct BindingPublication {
    pub version: u8,
    pub bump: u8,
    pub lane: Address,
    pub owner: Address,
    pub updater: Address,
    pub generation: u64,
    pub sequence: u64,
    pub depth_epoch: u64,
    pub anchor: u64,
    pub min_anchor: u64,
    pub max_anchor: u64,
    pub slot: u64,
    pub time: i64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
    pub active: bool,
    pub terms: BindingTerms,
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType)]
pub struct FirmPublication {
    pub updater: Address,
    pub anchor: u64,
    pub expiry_slot: u64,
    pub expiry_time: i64,
    pub terms: BindingTerms,
}

#[derive(Accounts)]
pub struct EnrollBinding {
    pub governance: Signer,
    #[account(mut)]
    pub owner: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,has_one=registration,constraint=lane.version==VERSION && lane.active==1 @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    #[account(init,payer=owner,space=8+BindingPublication::INIT_SPACE,seeds=[b"firm",lane.address().as_ref()],bump)]
    pub publication: Box<BorshAccount<BindingPublication>>,
    pub system_program: Program<System>,
}

#[derive(Accounts)]
pub struct PublishBinding {
    pub owner: Signer,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,constraint=registration.version==VERSION && registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,has_one=registration,constraint=lane.version==VERSION && lane.active==1 @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    #[account(mut,seeds=[b"firm",lane.address().as_ref()],bump=publication.bump,has_one=lane,has_one=owner,constraint=publication.version==VERSION @ Fault::Version)]
    pub publication: Box<BorshAccount<BindingPublication>>,
}

#[derive(Accounts)]
pub struct ChangeBinding {
    pub signer: Signer,
    #[account(mut,seeds=[b"firm",publication.lane.as_ref()],bump=publication.bump,constraint=publication.version==VERSION @ Fault::Version)]
    pub publication: Box<BorshAccount<BindingPublication>>,
}

impl BindingPublication {
    pub(crate) fn replace(
        &mut self,
        next: FirmPublication,
        depth_epoch: u64,
        expected: u64,
    ) -> Result<()> {
        let now = orders::now()?;
        let (lo, hi) = next
            .terms
            .anchor_interval()
            .map_err(|_| Fault::MakerBinding)?;
        require!(
            self.sequence == expected
                && (lo..=hi).contains(&next.anchor)
                && now.slot < next.expiry_slot
                && now.time < next.expiry_time,
            Fault::MakerBinding
        );
        self.active = true;
        self.updater = next.updater;
        self.depth_epoch = depth_epoch;
        self.anchor = next.anchor;
        self.min_anchor = lo;
        self.max_anchor = hi;
        self.slot = now.slot;
        self.time = now.time;
        self.expiry_slot = next.expiry_slot;
        self.expiry_time = next.expiry_time;
        self.terms = next.terms;
        advance(&mut self.generation)?;
        advance(&mut self.sequence)
    }

    pub(crate) fn reprice(&mut self, signer: Address, expected: u64, anchor: u64) -> Result<()> {
        let now = orders::now()?;
        require!(
            self.active
                && self.sequence == expected
                && (signer == self.owner || signer == self.updater)
                && now.slot < self.expiry_slot
                && now.time < self.expiry_time
                && (self.min_anchor..=self.max_anchor).contains(&anchor),
            Fault::MakerBinding
        );
        self.anchor = anchor;
        self.slot = now.slot;
        self.time = now.time;
        advance(&mut self.sequence)
    }

    pub(crate) fn revoke(&mut self, signer: Address, expected: u64) -> Result<()> {
        require!(
            self.active && signer == self.owner && self.sequence == expected,
            Fault::MakerBinding
        );
        self.active = false;
        advance(&mut self.generation)?;
        advance(&mut self.sequence)
    }
}
