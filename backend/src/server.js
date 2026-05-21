import app from './app.js';
import logger from './utils/logger.js';

const PORT = parseInt(process.env.PORT || '4000', 10);

app.listen(PORT, '0.0.0.0', () => {
  logger.info(`BBG677 Backend API listening on port ${PORT}`);
  logger.info(`OpenAPI docs: http://localhost:${PORT}/api/docs`);
});

process.on('SIGTERM', () => { logger.info('SIGTERM received, shutting down'); process.exit(0); });
process.on('SIGINT',  () => { logger.info('SIGINT received, shutting down');  process.exit(0); });
